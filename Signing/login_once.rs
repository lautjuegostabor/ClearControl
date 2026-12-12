// Appended to the pinned gsa module. Same bounded SRP/2FA stages as
// BariStore's login_on, but with one explicit provider and no route rotation.
// Never return the raw upstream message: it may contain account metadata.
fn grimoire_login_error(error: LoginError, stage: &'static str) -> &'static str {
    match error {
        LoginError::WrongPassword(_) => "authentication_credentials_or_limit",
        LoginError::IdentityRefused(_) => "authentication_identity_refused",
        LoginError::ServiceRefused(_) => "authentication_service_refused",
        LoginError::Cancelled => "authentication_cancelled",
        LoginError::Stop(message) => {
            if message.contains("locked") || message.contains("-20209") {
                "authentication_account_locked"
            } else if message.contains("limiting") || message.contains("429") {
                "authentication_rate_limited"
            } else {
                "authentication_apple_stopped"
            }
        }
        LoginError::Other(message) => {
            if message.contains("-21669") || message.contains("too many wrong codes") {
                "authentication_code_rejected"
            } else { stage }
        }
    }
}

pub async fn grimoire_signing_login_once(email:&str,password:&str,server:&str,ask:&CodeAsker)->Result<(), &'static str>{
    if !SERVERS.contains(&server){return Err("server_not_allowed");}
    let advertised=Anisette::advertised(&http_client(),server).await.map_err(|_|"authentication_anisette_unavailable")?;
    let gs=GrandSlam::connect(server,&advertised,Claim::Advertised).await.map_err(|_|"authentication_anisette_connection")?;
    let email=email.trim().to_lowercase();
    let mut stage=srp_login(&gs,&email,password).await.map_err(|e|grimoire_login_error(e,"authentication_srp_failed"))?;
    // Apple may require a second legitimate challenge after verifying the
    // first. Never request a third challenge or restart authentication.
    for _ in 0..2 {
        match stage {
            Stage::LoggedIn(_) => break,
            Stage::TrustedDevice { ref spd, sent } => {
                trusted_device(&gs,spd,sent,ask).await.map_err(|e|grimoire_login_error(e,"authentication_trusted_device_failed"))?;
            }
            Stage::Sms(ref spd) => {
                sms(&gs,spd,ask).await.map_err(|e|grimoire_login_error(e,"authentication_sms_failed"))?;
            }
        }
        stage=srp_login(&gs,&email,password).await.map_err(|e|grimoire_login_error(e,"authentication_post_verification_failed"))?;
    }
    let Stage::LoggedIn(spd)=stage else{return Err("authentication_additional_factor");};
    let s=|k:&str|spd.get(k).and_then(Value::as_string).unwrap_or("").to_string();
    let b=|k:&str|spd.get(k).and_then(Value::as_data).map(<[u8]>::to_vec).unwrap_or_default();
    let mut account=Account{email,adsid:s("adsid"),idms_token:s("GsIdmsToken"),session_key:b("sk"),c:b("c"),first_name:s("fn"),last_name:s("ln"),xcode_token:String::new(),xcode_expiry_ms:0};
    if account.adsid.is_empty() || account.idms_token.is_empty() || account.session_key.is_empty() {
        return Err("authentication_session_incomplete");
    }
    app_token(&gs,&mut account).await.map_err(|e|grimoire_login_error(e,"authentication_token_failed"))?;
    if account.xcode_token.is_empty() || !account.token_fresh() {
        return Err("authentication_token_invalid");
    }
    state::write_private(&state::path("anisette-server"),format!("{}\n{}",server,Claim::Advertised.name()).as_bytes()).map_err(|_|"authentication_storage_failed")?;
    account.save().map_err(|_|"authentication_storage_failed")?;
    Ok(())
}

#[cfg(test)]
mod grimoire_login_tests {
    use super::*;
    #[test]
    fn safe_error_categories() {
        assert_eq!(grimoire_login_error(LoginError::WrongPassword("secret".into()),"stage"),"authentication_credentials_or_limit");
        assert_eq!(grimoire_login_error(LoginError::Stop("Apple is limiting sign-ins".into()),"stage"),"authentication_rate_limited");
        assert_eq!(grimoire_login_error(LoginError::Other("secret -21669".into()),"stage"),"authentication_code_rejected");
        assert_eq!(grimoire_login_error(LoginError::Other("private data".into()),"stage"),"stage");
    }
}
