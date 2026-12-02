import PedalMacOSTTSModules
import Testing

struct KokoroVoiceCatalogTests {
    let catalog = KokoroVoiceCatalog()

    @Test func hasAll54VoicesInNineLanguages() {
        #expect(catalog.voices.count == 54)
        #expect(catalog.groups.count == 9)
        #expect(catalog.groups.reduce(0) { $0 + $1.voices.count } == 54)
        #expect(Set(catalog.voices.map(\.id)).count == 54)
    }

    @Test func namesLanguageAndGenderComeFromTheId() {
        let heart = catalog.voice(id: "af_heart")
        #expect(heart?.name == "Heart")
        #expect(heart?.language == "American English")
        #expect(heart?.isFemale == true)
        #expect(catalog.voice(id: "bm_george")?.isFemale == false)
        #expect(catalog.voice(id: "bm_george")?.language == "British English")
    }

    @Test func unknownVoiceIsNil() {
        #expect(catalog.voice(id: "xx_nobody") == nil)
    }
}
