//
//  PresetRevision.swift
//  从 Customizer/PresetDocument.swift 抽出：编译时排除 Customizer（SwiftUI 宏插件在 CLT 不可用），
//  但 TouchBarController 仍需要该类型。
//

import CryptoKit
import Foundation

/// Identifies the exact bytes consumed by both the editor and the Touch Bar loader.
struct PresetRevision: Equatable {
    let url: URL
    private let digest: Data

    init(url: URL, data: Data) {
        self.url = url.standardizedFileURL
        digest = Data(SHA256.hash(data: data))
    }
}

enum PresetAlign: String, CaseIterable, Identifiable {
    case left, center, right
    var id: String { rawValue }
    var titleKey: String { rawValue.capitalized }
    var title: String { L10n.tr(titleKey) }
}
