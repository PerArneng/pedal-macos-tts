import Foundation
import PedalMacOSTTSInterfaces
import PedalMacOSTTSModules
import Testing

struct DefaultMessageParserTests {
    let parser = DefaultMessageParser()

    @Test func plainTextIsSpokenTrimmed() {
        #expect(parser.parse(Data("  hello there \n".utf8)) == .speak(SpeechRequest(text: "hello there")))
    }

    @Test func jsonCarriesVoiceAndSpeed() {
        let message = parser.parse(Data(#"{"text": "Cheerio", "voice": "bm_george", "speed": 1.2}"#.utf8))
        #expect(message == .speak(SpeechRequest(text: "Cheerio", voice: "bm_george", speed: 1.2)))
    }

    @Test func jsonStopCommand() {
        #expect(parser.parse(Data(#"{"command": "STOP"}"#.utf8)) == .stop)
    }

    @Test func unknownCommandIsIgnored() {
        #expect(parser.parse(Data(#"{"command": "dance"}"#.utf8)) == .ignored(reason: "unknown command 'dance'"))
    }

    @Test func jsonWithoutTextIsIgnored() {
        #expect(parser.parse(Data(#"{"voice": "af_heart"}"#.utf8)) == .ignored(reason: "JSON without text"))
    }

    @Test func braceTextThatIsNotJsonIsSpoken() {
        #expect(parser.parse(Data("{not json".utf8)) == .speak(SpeechRequest(text: "{not json")))
    }

    @Test func emptyAndWhitespaceAreIgnored() {
        #expect(parser.parse(Data()) == .ignored(reason: "empty"))
        #expect(parser.parse(Data(" \n\t".utf8)) == .ignored(reason: "empty"))
    }

    @Test func invalidUTF8IsIgnored() {
        #expect(parser.parse(Data([0xFF, 0xFE, 0x00, 0xC3])) == .ignored(reason: "not UTF-8"))
    }
}
