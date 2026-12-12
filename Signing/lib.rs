//! Native iOS static library adapter to the pinned MIT BariStore modules.
//! Profile-only unattended renewal. Only renew profiles for the existing installation; no certificate creation, app signing or removal.
#[macro_export]
macro_rules! logf { ($($arg:tt)*) => {{}}; }
mod apple;
mod device;
mod pairing;
mod der;
mod hash;
mod siphash;
mod srp;
mod state;
mod setup;

use base64::{engine::general_purpose::STANDARD, Engine};
use plist::{Dictionary,Value};
use serde::Deserialize;
use serde_json::json;
use std::{ffi::{CStr,CString,c_char},path::Path, sync::Mutex,time::{Duration,SystemTime,UNIX_EPOCH}};
use apple::{gsa,portal::Portal};
use device::{session::Session,services};
use pairing::record::PairingRecord;
static LOCK: Mutex<()> = Mutex::new(());
static REFRESH_CANCEL: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
#[no_mangle]
pub extern "C" fn grimoire_signing_cancel_refresh(){REFRESH_CANCEL.store(true,std::sync::atomic::Ordering::SeqCst);}
async fn wait_for_refresh_cancel(){
    while !REFRESH_CANCEL.load(std::sync::atomic::Ordering::SeqCst){
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
}
static RENEWAL_ONLY: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
pub(crate) fn renewal_only() -> bool { RENEWAL_ONLY.load(std::sync::atomic::Ordering::SeqCst) }
struct RenewalGuard;
impl RenewalGuard {
    fn start() -> Self { RENEWAL_ONLY.store(true,std::sync::atomic::Ordering::SeqCst); Self }
}
impl Drop for RenewalGuard {
    fn drop(&mut self) { RENEWAL_ONLY.store(false,std::sync::atomic::Ordering::SeqCst); }
}
fn portal_failure(stage: &str, error: apple::portal::PortalError) -> String {
    if error.code != 0 { return format!("portal:{stage}:apple_code={}",error.code); }
    let kind = match error.message.as_str() {
        "portal_headers_failed" | "portal_transport_timeout" | "portal_transport_connect" |
        "portal_transport_failed" | "portal_body_failed" | "renewal_identity_missing" |
        "renewal_identity_rejected" => error.message.clone(),
        other => match other.strip_prefix("portal_http_").and_then(|n| n.parse::<u16>().ok()) {
            Some(n) if (100..=599).contains(&n) => format!("http={n}"),
            _ => "invalid_or_refused_response".into(),
        },
    };
    format!("portal:{stage}:{kind}")
}

#[derive(Deserialize)]
struct Input { bundles: Vec<BundleInput>, previousExpiry: u64 }
#[derive(Deserialize)]
struct BundleInput { bundleID: String, profile: String, signingCertificateSHA256: Option<String> }

fn profile(data: &[u8]) -> Result<Dictionary,&'static str> {
    if data.len() > 1_000_000 { return Err("profile_invalid"); }
    let start = data.windows(6).position(|x| x == b"<plist").ok_or("profile_invalid")?;
    let end = data[start..].windows(8).position(|x| x == b"</plist>").ok_or("profile_invalid")? + start + 8;
    plist::from_bytes::<Value>(&data[start..end]).ok().and_then(Value::into_dictionary).ok_or("profile_invalid")
}
fn expiry(d: &Dictionary) -> Option<u64> {
    match d.get("ExpirationDate")? {
        Value::Date(x) => SystemTime::from(*x).duration_since(UNIX_EPOCH).ok().map(|x|x.as_secs()),
        _ => None,
    }
}
fn team(d: &Dictionary) -> Option<&str> {
    d.get("TeamIdentifier")?.as_array()?.first()?.as_string()
}
fn app_id(d: &Dictionary) -> Option<&str> {
    d.get("Entitlements")?.as_dictionary()?.get("application-identifier")?.as_string()
}
fn certs(d: &Dictionary) -> Vec<&[u8]> {
    d.get("DeveloperCertificates").and_then(Value::as_array).into_iter().flatten().filter_map(Value::as_data).collect()
}
fn device_allowed(d: &Dictionary,udid: &str) -> bool {
    let norm = |s: &str| s.replace('-', "").to_lowercase();
    !udid.is_empty() && d.get("ProvisionedDevices").and_then(Value::as_array).into_iter().flatten()
        .filter_map(Value::as_string).any(|x|norm(x)==norm(udid))
}
fn verify(old: &Dictionary,new: &Dictionary,udid: &str,previous: u64,now: u64,fingerprint: Option<&str>) -> Result<u64,&'static str> {
    if team(old).is_none() || team(old)!=team(new) || app_id(old).is_none() || app_id(old)!=app_id(new) {
        return Err("profile_identity_mismatch");
    }
    let old_certs=certs(old);let new_certs=certs(new);
    let cert_end=if let Some(fingerprint)=fingerprint {
        use sha2::{Digest,Sha256};
        if fingerprint.len()!=64||!fingerprint.bytes().all(|c|c.is_ascii_hexdigit()){return Err("certificate_changed");}
        let matches:Vec<_>=old_certs.iter().filter(|c|hex::encode(Sha256::digest(c))==fingerprint).collect();
        if matches.len()!=1||!new_certs.contains(matches[0]){return Err("certificate_changed");}
        let cert=der::cert_info(matches[0]).map_err(|_|"certificate_changed")?;
        if cert.not_before>now||cert.not_after<=now+3600{return Err("signing_certificate_expires");}
        cert.not_after
    }else{
        // Imported/legacy installation has no trustworthy leaf stamp.
        if old_certs.is_empty() || !old_certs.iter().all(|c|new_certs.contains(c)) {return Err("certificate_changed");}
        u64::MAX
    };
    if old.get("Entitlements")!=new.get("Entitlements") {return Err("entitlements_changed");}
    if !device_allowed(old,udid) || !device_allowed(new,udid) {return Err("device_mismatch");}
    let e=expiry(new).ok_or("profile_invalid")?.min(cert_end);
    let old_e=expiry(old).ok_or("profile_invalid")?.min(cert_end);
    if cert_end<=old_e.max(previous).saturating_add(60){return Err("signing_certificate_expires");}
    if e <= now+3600 || e <= old_e.max(previous).saturating_add(60) {return Err("profile_not_extended");}
    Ok(e)
}
// Compare complete CMS bytes received back from the device. Never persist other profiles.
async fn readback(session: &Session, expected: &[(&[u8], u64)]) -> Result<u64,String> {
    let mut conn = services::ServiceConn::open(session, services::MISAGENT).await
        .map_err(|_| "profile_readback_unavailable")?;
    let mut request = Dictionary::new();
    request.insert("MessageType".into(), Value::String("CopyAll".into()));
    request.insert("ProfileType".into(), Value::String("Provisioning".into()));
    let reply = conn.request(&request).await.map_err(|_| "profile_readback_unavailable")?;
    if reply.get("Status").and_then(Value::as_unsigned_integer) != Some(0) {
        return Err("profile_readback_refused".into());
    }
    let installed = reply.get("Payload").and_then(Value::as_array).ok_or("profile_readback_invalid")?;
    verified_expiry(expected, installed)
}
const REQUIRED_PROFILE_COUNT: usize = 3;
// Three 1 MB profiles may each expand by 4/3 in Base64; retain a bounded input.
const MAX_RENEWAL_INPUT: usize = 4_100_000;
fn verified_expiry(expected: &[(&[u8], u64)], installed: &[Value]) -> Result<u64,String> {
    if expected.len() != REQUIRED_PROFILE_COUNT ||
        expected.iter().enumerate().any(|(i,(bytes,_))| expected[..i].iter().any(|(other,_)| other==bytes)) {
        return Err("profile_readback_invalid".into());
    }
    let matched = expected.iter().filter(|(bytes,_)| installed.iter().any(|p| p.as_data() == Some(*bytes))).count();
    match matched {
        REQUIRED_PROFILE_COUNT => Ok(expected.iter().map(|(_,e)| *e).min().unwrap()),
        0 => Err("profile_readback_missing".into()),
        _ => Err("profile_readback_partial".into()),
    }
}
fn valid_bundle_inventory(ids: &[&str]) -> bool {
    if ids.len()!=REQUIRED_PROFILE_COUNT || ids[0].is_empty() {return false;}
    let prefix=format!("{}.",ids[0]);
    ids[1..].iter().all(|id| id.starts_with(&prefix) && id.len()>prefix.len()) &&
        ids.iter().enumerate().all(|(i,id)| !ids[..i].contains(id))
}
#[cfg(test)]
mod readback_tests {
    use super::*;
    #[test] fn all_three_exact_profiles_required() {
        let app=b"test app cms".as_slice(); let controls=b"test controls cms".as_slice(); let widgets=b"test widgets cms".as_slice();
        let expected=[(app,2000),(controls,1900),(widgets,1800)];
        let a=Value::Data(app.to_vec());let c=Value::Data(controls.to_vec());let w=Value::Data(widgets.to_vec());
        assert_eq!(verified_expiry(&expected,&[w.clone(),a.clone(),c.clone()]),Ok(1800));
        assert_eq!(verified_expiry(&expected,&[a.clone(),c.clone()]),Err("profile_readback_partial".into()));
        assert_eq!(verified_expiry(&expected,&[a.clone()]),Err("profile_readback_partial".into()));
        assert_eq!(verified_expiry(&expected,&[Value::Data(b"other".to_vec())]),Err("profile_readback_missing".into()));
        assert_eq!(verified_expiry(&expected,&[a.clone(),a.clone(),c.clone()]),Err("profile_readback_partial".into()));
        assert_eq!(verified_expiry(&[(app,2000),(app,1900),(widgets,1800)],&[a.clone(),w.clone()]),Err("profile_readback_invalid".into()));
        assert_eq!(verified_expiry(&expected[..2],&[a,c,w]),Err("profile_readback_invalid".into()));
    }
    #[test] fn inventory_rejects_missing_duplicate_and_unrelated_bundles() {
        assert!(valid_bundle_inventory(&["app","app.controls","app.widgets"]));
        assert!(valid_bundle_inventory(&["app.TEAM","app.TEAM.controls","app.TEAM.widgets"]));
        assert!(!valid_bundle_inventory(&["app","app.controls"]));
        assert!(!valid_bundle_inventory(&["app","app.controls","app.controls"]));
        assert!(!valid_bundle_inventory(&["app","app.controls","other.widgets"]));
        assert!(!valid_bundle_inventory(&["app","app.controls","app."]));
        assert!(!valid_bundle_inventory(&["app","app.controls","app.widgets","app.extra"]));
    }
}
async fn renew(input: Input) -> Result<u64,String> {
    if !valid_bundle_inventory(&input.bundles.iter().map(|b| b.bundleID.as_str()).collect::<Vec<_>>()) {return Err("expected_grimoire_profiles".into());}
    let mut old=Vec::new();
    for b in &input.bundles {
        let p=profile(&STANDARD.decode(&b.profile).map_err(|_|"profile_invalid")?)?;
        let id=app_id(&p).ok_or("profile_invalid")?;
        if !id.split_once('.').map(|(_,rest)|rest==b.bundleID).unwrap_or(false) {return Err("profile_identity_mismatch".into());}
        old.push(p);
    }
    let team_id=team(&old[0]).ok_or("profile_invalid")?.to_string();
    if !old.iter().all(|p|team(p)==Some(team_id.as_str())) {return Err("profile_identity_mismatch".into());}
    let record=std::fs::read(state::path("pairing.plist")).ok().and_then(|x|PairingRecord::from_bytes(&x)).ok_or("pairing_missing")?;
    // The VPN may still be connecting when the notification automation invokes
    // the host. Retry only the authenticated local connection, before portal
    // access or any installation. A generic VPN interface is not evidence.
    let mut connected=None;
    for attempt in 0..3 {
        match tokio::time::timeout(Duration::from_secs(8),Session::open(&record)).await {
            Ok(Ok(session))=>{connected=Some(session);break;},
            _ if attempt<2=>tokio::time::sleep(Duration::from_secs(1)).await,
            _=>break,
        }
    }
    let session=connected.ok_or("vpn_or_pairing_unavailable")?;
    if !old.iter().all(|p|device_allowed(p,&session.udid)) {return Err("device_mismatch".into());}
    // gsa::resume uses the imported session; it never initiates a password login.
    let (gs,account)=gsa::resume().await.map_err(|e| match e.as_str() {
        "renewal_identity_missing" => "renewal_identity_missing",
        "renewal_identity_rejected" => "renewal_identity_rejected",
        _ => "session_unavailable",
    })?;
    let portal=Portal{gs:&gs,account:&account};
    let teams=portal.teams().await.map_err(|e|portal_failure("listTeams",e))?;
    if !teams.iter().any(|t|t.id==team_id) {return Err("portal:team_not_authorized".into());}
    let ids=portal.app_ids(&team_id).await.map_err(|e|portal_failure("listAppIds",e))?;
    let now=SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default().as_secs();
    let mut fresh=Vec::new();
    // Preflight every profile completely before installing any.
    for (b,p) in input.bundles.iter().zip(old.iter()) {
        let app=ids.iter().find(|a|a.identifier==b.bundleID).ok_or("app_id_missing")?;
        let raw=portal.profile(&team_id,app).await.map_err(|e|portal_failure("downloadTeamProvisioningProfile",e))?;
        let candidate=profile(&raw)?;
        let e=verify(p,&candidate,&session.udid,input.previousExpiry,now,b.signingCertificateSHA256.as_deref())?;
        fresh.push((raw,e));
    }
    let mut install_failed=false;
    for (raw,_) in &fresh {
        if services::install_profile(&session,raw).await.is_err() {
            install_failed=true; break;
        }
    }
    let expected: Vec<(&[u8],u64)> = fresh.iter().map(|(raw,e)| (raw.as_slice(),*e)).collect();
    let result=readback(&session,&expected).await;
    match (install_failed,result) {
        (false,result) => result,
        (true,Ok(_)) => Err("device_install_uncertain".into()),
        (true,Err(code)) if code=="profile_readback_partial" => Err(code),
        (true,Err(_)) => Err("device_install_unconfirmed".into()),
    }
}
fn execute(dir:&str,bytes:&[u8])->Result<u64,String>{
    if bytes.len()>MAX_RENEWAL_INPUT || !Path::new(dir).is_absolute(){return Err("input_invalid".into());}
    let _guard=LOCK.try_lock().map_err(|_|"engine_busy")?;
    let _renewal=RenewalGuard::start();
    REFRESH_CANCEL.store(false,std::sync::atomic::Ordering::SeqCst);
    std::env::set_var("BARISTORE_HOME",dir);
    let route=std::fs::read_to_string(state::path("anisette-server")).map_err(|_|"session_unavailable")?;
    if !route.lines().next().map(|x|x.starts_with("https://")).unwrap_or(false){return Err("session_route_invalid".into());}
    let input:Input=serde_json::from_slice(bytes).map_err(|_|"input_invalid")?;
    let rt=tokio::runtime::Builder::new_multi_thread().worker_threads(2).enable_all().build().map_err(|_|"engine_unavailable")?;
    let r=rt.block_on(async {tokio::select! {
        result=tokio::time::timeout(Duration::from_secs(120),renew(input))=>result.map_err(|_|"timeout")?,
        _=wait_for_refresh_cancel()=>Err("refresh_cancelled".into()),
    }});
    rt.shutdown_timeout(Duration::from_secs(2));
    r
}
// Same conservative profile-only operation for the independent recovery binary.
pub fn recover_profiles(dir:&str,bytes:&[u8])->Result<u64,String>{execute(dir,bytes)}
#[no_mangle]
pub unsafe extern "C" fn grimoire_signing_refresh(dir:*const c_char,data:*const u8,len:usize)->*mut c_char{
    let result=std::panic::catch_unwind(||{
        if dir.is_null()||data.is_null()||len>MAX_RENEWAL_INPUT{return Err("input_invalid".into());}
        let path=CStr::from_ptr(dir).to_str().map_err(|_|"input_invalid")?;
        execute(path,std::slice::from_raw_parts(data,len))
    }).unwrap_or(Err("engine_unavailable".into()));
    // execute() succeeds only after all three profiles were read back exactly.
    let response=match result{Ok(e)=>json!({"ok":true,"expiry":e,"profilesVerified":true}),Err(code)=>json!({"ok":false,"code":code,"profilesVerified":false})};
    CString::new(response.to_string()).map(CString::into_raw).unwrap_or(std::ptr::null_mut())
}
#[no_mangle]
pub unsafe extern "C" fn grimoire_signing_free(value:*mut c_char){if !value.is_null(){drop(CString::from_raw(value));}}

// Read-only diagnostic entry point. Reuses the authorized pairing, never the Apple account.
fn diagnostic_find_bool(v: &Value, key: &str, out: &mut Vec<bool>) {
    match v {
        Value::Dictionary(d) => {
            if let Some(b)=d.get(key).and_then(Value::as_boolean) { out.push(b); }
            for (_,v) in d { diagnostic_find_bool(v,key,out); }
        },
        Value::Array(a) => for v in a { diagnostic_find_bool(v,key,out); },
        _ => {}
    }
}
async fn diagnostic_core(session:&Session, feature:&str, input:device::xpc::Xpc)->Result<Value,String>{
    use device::xpc::{RemoteXpc,Xpc};
    let name="com.apple.coredevice.deviceinfo";
    let conn=session.connect(&[name]).await?;
    let mut x=RemoteXpc::connect(conn).await?;
    let msg=Xpc::Dict(vec![
        ("CoreDevice.CoreDeviceDDIProtocolVersion".into(),Xpc::Int(2)),
        ("CoreDevice.coreDeviceVersion".into(),Xpc::Dict(vec![
            ("components".into(),Xpc::Array(vec![Xpc::Uint(629),Xpc::Uint(3)])),
            ("originalComponentsCount".into(),Xpc::Int(2)),
            ("stringValue".into(),Xpc::String("629.3".into()))
        ])),
        ("CoreDevice.deviceIdentifier".into(),Xpc::String(uuid::Uuid::new_v4().to_string())),
        ("CoreDevice.input".into(),input),
        ("CoreDevice.invocationIdentifier".into(),Xpc::String(uuid::Uuid::new_v4().to_string())),
        ("CoreDevice.featureIdentifier".into(),Xpc::String(feature.into())),
        ("CoreDevice.action".into(),Xpc::Dict(vec![]))
    ]);
    x.send(&msg,true).await?;
    let v=x.recv().await?.to_plist();
    let d=v.as_dictionary().ok_or("invalid_reply")?;
    d.get("CoreDevice.output").cloned().ok_or_else(|| {
        let code=d.get("CoreDevice.error").and_then(Value::as_dictionary).and_then(|e|e.get("code")).and_then(Value::as_signed_integer);
        code.map(|x|format!("coredevice_error_{x}")).unwrap_or("no_output".into())
    })
}
async fn diagnostic_ringer(session:&Session)->Result<Value,String>{
    use device::xpc::{RemoteXpc,Xpc};
    let name="com.apple.springboard.ringerstate";
    let conn=session.connect(&["com.apple.mobile.notification_proxy.remote"]).await?;
    let mut x=RemoteXpc::connect(conn).await?;
    x.send(&Xpc::Dict(vec![
        ("Command".into(),Xpc::String("GetNotificationState".into())),
        ("Name".into(),Xpc::String(name.into()))
    ]),true).await?;
    loop {
        let v=x.recv().await?.to_plist();
        if let Some(d)=v.as_dictionary() {
            if d.get("Command").and_then(Value::as_string)==Some("RelayNotificationState") &&
               d.get("Name").and_then(Value::as_string)==Some(name) {
                let status=d.get("Status").and_then(Value::as_signed_integer).unwrap_or(0);
                if status!=0 {return Err(format!("notify_status_{status}"));}
                return d.get("State").filter(|v|matches!(v,Value::Integer(_))).cloned().ok_or("missing_state".into());
            }
        }
    }
}
async fn diagnostic_remote()->Result<serde_json::Value,String>{
    use device::xpc::Xpc;
    let record=std::fs::read(state::path("pairing.plist")).ok().and_then(|x|PairingRecord::from_bytes(&x)).ok_or("pairing_missing")?;
    let session=tokio::time::timeout(Duration::from_secs(12),Session::open(&record)).await.map_err(|_|"pairing_timeout")?.map_err(|_|"vpn_or_pairing_unavailable")?;
    if record.peer.udid!=session.udid {return Err("device_mismatch".into());}
    let has_core=session.services.contains_key("com.apple.coredevice.deviceinfo");
    let has_notify=session.services.contains_key("com.apple.mobile.notification_proxy.remote");
    let (rotation,airplane,ringer)=tokio::join!(
        tokio::time::timeout(Duration::from_secs(4),diagnostic_core(&session,"com.apple.coredevice.feature.getdisplayinfo",Xpc::Dict(vec![]))),
        tokio::time::timeout(Duration::from_secs(4),diagnostic_core(&session,"com.apple.coredevice.feature.querymobilegestalt",Xpc::Dict(vec![("keys".into(),Xpc::Array(vec![Xpc::String("AirplaneMode".into())]))]))),
        tokio::time::timeout(Duration::from_secs(4),diagnostic_ringer(&session))
    );
    fn state_result(v:Result<Result<Value,String>,tokio::time::error::Elapsed>,key:&str,advertised:bool)->serde_json::Value{
        if !advertised{return json!({"status":"service_missing"});}
        match v {
            Ok(Ok(v))=>{
                let mut found=Vec::new();diagnostic_find_bool(&v,key,&mut found);
                if !found.is_empty() && found.iter().all(|x|*x==found[0]) {
                    json!({"status":"candidate","value":found[0]})
                }else{json!({"status":"field_missing_or_ambiguous"})}
            },
            Ok(Err(e))=>json!({"status":if e.starts_with("coredevice_error_"){e}else{"query_failed".into()}}),
            Err(_)=>json!({"status":"timeout"})
        }
    }
    let r=if !has_notify{json!({"status":"service_missing"})}else{match ringer {
        Ok(Ok(Value::Integer(n)))=>json!({"status":"raw_unvalidated","raw":n.as_signed().map(|x|x.to_string()).or_else(||n.as_unsigned().map(|x|x.to_string()))}),
        Ok(Ok(_))=>json!({"status":"invalid_reply"}),
        Ok(Err(e))=>json!({"status":if e.starts_with("notify_status_"){e}else{"query_failed".into()}}),
        Err(_)=>json!({"status":"timeout"})
    }};
    let services = json!({
        "accessibility":session.services.contains_key("com.apple.accessibility.axAuditDaemon.remoteserver.shim.remote"),
        "configuration":session.services.contains_key("com.apple.coredevice.configuration"),
        "orientation":session.services.contains_key("com.apple.coredevice.devicecontrol"),
        "notification_proxy":has_notify
    });
    Ok(json!({"connection":"authenticated","rotation":state_result(rotation,"currentDeviceOrientationLocked",has_core),
              "airplane":state_result(airplane,"AirplaneMode",has_core),"ringer":r,"services":services}))
}
#[no_mangle]
pub unsafe extern "C" fn grimoire_diagnose_states(dir:*const c_char)->*mut c_char{
    let result=std::panic::catch_unwind(||->Result<serde_json::Value,String>{
        if dir.is_null(){return Err("input_invalid".into());}
        let path=CStr::from_ptr(dir).to_str().map_err(|_|"input_invalid")?;
        if !Path::new(path).is_absolute(){return Err("input_invalid".into());}
        let _guard=LOCK.try_lock().map_err(|_|"engine_busy")?;
        struct RestoreHome(Option<std::ffi::OsString>);
        impl Drop for RestoreHome {fn drop(&mut self){match self.0.take(){Some(v)=>std::env::set_var("BARISTORE_HOME",v),None=>std::env::remove_var("BARISTORE_HOME")}}}
        let _home=RestoreHome(std::env::var_os("BARISTORE_HOME"));
        std::env::set_var("BARISTORE_HOME",path);
        let rt=tokio::runtime::Builder::new_multi_thread().worker_threads(2).enable_all().build().map_err(|_|"engine_unavailable")?;
        let r=rt.block_on(diagnostic_remote());rt.shutdown_timeout(Duration::from_secs(1));r
    }).unwrap_or(Err("engine_unavailable".into()));
    let response=result.unwrap_or_else(|code|json!({"connection":code}));
    CString::new(response.to_string()).map(CString::into_raw).unwrap_or(std::ptr::null_mut())
}
