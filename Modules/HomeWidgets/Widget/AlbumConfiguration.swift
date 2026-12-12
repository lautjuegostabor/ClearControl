import Foundation
import Photos
import AppIntents

struct AlbumEntity: AppEntity {
    let id: String
    let title: String
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Álbum de Fotos"
    static var defaultQuery = AlbumEntityQuery()
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)")
    }
}
struct AlbumEntityQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [AlbumEntity] {
        guard AlbumLibrary.authorized else { return [] }
        let collections = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: identifiers, options: nil)
        var result: [AlbumEntity] = []
        collections.enumerateObjects { album, _, _ in
            result.append(AlbumEntity(id: album.localIdentifier, title: album.localizedTitle ?? "Álbum"))
        }
        return result
    }
    func suggestedEntities() async throws -> [AlbumEntity] {
        guard AlbumLibrary.authorized else { return [] }
        var result: [AlbumEntity] = []
        let albums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        albums.enumerateObjects { album, _, _ in
            result.append(AlbumEntity(id: album.localIdentifier, title: album.localizedTitle ?? "Álbum"))
        }
        for subtype in [PHAssetCollectionSubtype.smartAlbumFavorites, .smartAlbumUserLibrary] {
            PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: subtype, options: nil).enumerateObjects { album, _, _ in
                result.append(AlbumEntity(id: album.localIdentifier, title: album.localizedTitle ?? "Álbum"))
            }
        }
        return result.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
}
enum AlbumLibrary {
    static var authorized: Bool {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        return status == .authorized || status == .limited
    }
}
enum AlbumRotation: Int, AppEnum {
    case five = 5, fifteen = 15, halfHour = 30, hour = 60, twoHours = 120
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Rotación de fotos"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .five: "5 minutos", .fifteen: "15 minutos", .halfHour: "30 minutos", .hour: "1 hora", .twoHours: "2 horas"
    ]
    var seconds: TimeInterval { Double(rawValue) * 60 }
}
enum AlbumOpacity: Int, AppEnum {
    case zero = 0, five = 5, ten = 10, fifteen = 15, twenty = 20, twentyFive = 25, thirty = 30, thirtyFive = 35, forty = 40, fortyFive = 45, fifty = 50, fiftyFive = 55, sixty = 60, sixtyFive = 65, seventy = 70, seventyFive = 75, eighty = 80, eightyFive = 85, ninety = 90, ninetyFive = 95, full = 100
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Opacidad de foto"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .zero: "0 %",
        .five: "5 %",
        .ten: "10 %",
        .fifteen: "15 %",
        .twenty: "20 %",
        .twentyFive: "25 %",
        .thirty: "30 %",
        .thirtyFive: "35 %",
        .forty: "40 %",
        .fortyFive: "45 %",
        .fifty: "50 %",
        .fiftyFive: "55 %",
        .sixty: "60 %",
        .sixtyFive: "65 %",
        .seventy: "70 %",
        .seventyFive: "75 %",
        .eighty: "80 %",
        .eightyFive: "85 %",
        .ninety: "90 %",
        .ninetyFive: "95 %",
        .full: "100 %"
    ]
    var fraction: Double { Double(rawValue)/100 }
}
enum AlbumOrder: String, AppEnum {
    case sequential, shuffled
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Orden de fotos"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [.sequential: "Secuencial", .shuffled: "Aleatorio"]
}
