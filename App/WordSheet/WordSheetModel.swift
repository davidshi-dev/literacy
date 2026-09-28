import CoreGraphics
import Foundation
import LiteracyKit
import Observation

@MainActor @Observable
final class WordSheetModel {
    let passage: Passage
    private(set) var tokens: [WordToken]
    private(set) var saved: Set<String> = []
    var selected: Set<Int> = []
    private(set) var error: String?

    private let image: CGImage
    private let services: AppServices

    init(passage: Passage, image: CGImage, services: AppServices) {
        self.passage = passage
        self.image = image
        self.services = services
        tokens = services.segmenter.words(in: passage.text)
        refreshSaved()
    }

    var unsavedIndices: [Int] {
        tokens.indices.filter { !saved.contains(tokens[$0].text) }
    }

    func toggle(_ index: Int) {
        guard !saved.contains(tokens[index].text) else { return }   // FR-012: no re-adding
        if selected.contains(index) { selected.remove(index) } else { selected.insert(index) }
    }

    func merge(at index: Int) {
        tokens = services.segmenter.merge(tokens, at: index)
        selected = []
    }

    func split(at index: Int) {
        tokens = services.segmenter.split(tokens, at: index)
        selected = []
    }

    func saveSelected() {
        save(selected.sorted())
    }

    func saveAll() {
        save(unsavedIndices)
    }

    private func save(_ indices: [Int]) {
        let words = indices.map { tokens[$0] }
        guard !words.isEmpty else { return }
        do {
            let crop = try Crop.jpeg(from: image, box: passage.boundingBox)
            try services.store.save(words, source: NewSource(sentence: passage.text, cropJPEG: crop, origin: .screenshot))
            selected = []
            refreshSaved()
        } catch {
            self.error = "Couldn't save: \(error.localizedDescription)"
        }
    }

    private func refreshSaved() {
        saved = (try? services.store.savedSet(among: tokens.map(\.text))) ?? []
    }
}
