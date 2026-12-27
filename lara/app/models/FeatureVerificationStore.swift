import Foundation

final class FeatureVerificationStore {
    private static let manifestResource = "features.json"
    private struct Manifest: Decodable { let schema: Int; let features: [ManifestFeature] }
    private struct ManifestFeature: Decodable { let id: String; let title: String; let category: String; let requirements: [String]; let verifiedProfiles: [String] }
    private let profileIDsByFeature: [String: Set<String>]
    init(bundle: Bundle = .main) {
        guard let url = bundle.url(forResource: String(Self.manifestResource.dropLast(5)), withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let manifest = try? JSONDecoder().decode(Manifest.self, from: data), manifest.schema == 1 else {
            profileIDsByFeature = [:]
            return
        }
        let featureIDs = manifest.features.map { $0.id }
        guard Set(featureIDs).count == featureIDs.count else {
            profileIDsByFeature = [:]
            return
        }
        profileIDsByFeature = Dictionary(uniqueKeysWithValues: manifest.features.map { ($0.id, Set($0.verifiedProfiles)) })
    }
    func verifiedProfileIDs(for featureID: String) -> Set<String> {
        guard let profiles = profileIDsByFeature[featureID] else { return [] }
        return profiles
    }
    func isVerified(featureID: String, for profileID: String) -> Bool {
        guard !profileID.isEmpty, let ids = profileIDsByFeature[featureID] else { return false }
        return ids.contains(profileID)
    }
}
