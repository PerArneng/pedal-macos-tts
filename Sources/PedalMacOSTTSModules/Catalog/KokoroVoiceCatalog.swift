import PedalMacOSTTSInterfaces

/// The 54 Kokoro-82M voices. The first letter of an id is the language, the second the gender.
public struct KokoroVoiceCatalog: VoiceCatalog {
    public let voices: [Voice]
    public let groups: [VoiceGroup]

    public init() {
        let languages: [(prefix: Character, name: String)] = [
            ("a", "American English"), ("b", "British English"), ("e", "Spanish"), ("f", "French"),
            ("h", "Hindi"), ("i", "Italian"), ("j", "Japanese"), ("p", "Portuguese"), ("z", "Chinese"),
        ]
        let voices = Self.ids.compactMap { id -> Voice? in
            guard let prefix = id.first, let language = languages.first(where: { $0.prefix == prefix }) else {
                return nil
            }
            let name = id.split(separator: "_").dropFirst().joined(separator: " ").capitalized
            let isFemale = id.dropFirst().first == "f"
            return Voice(id: id, name: name, language: language.name, isFemale: isFemale)
        }
        self.voices = voices
        self.groups = languages.map { language in
            VoiceGroup(language: language.name, voices: voices.filter { $0.language == language.name })
        }.filter { !$0.voices.isEmpty }
    }

    public func voice(id: String) -> Voice? {
        voices.first { $0.id == id }
    }

    private static let ids = [
        "af_alloy", "af_aoede", "af_bella", "af_heart", "af_jessica", "af_kore", "af_nicole", "af_nova",
        "af_river", "af_sarah", "af_sky", "am_adam", "am_echo", "am_eric", "am_fenrir", "am_liam", "am_michael",
        "am_onyx", "am_puck", "am_santa",
        "bf_alice", "bf_emma", "bf_isabella", "bf_lily", "bm_daniel", "bm_fable", "bm_george", "bm_lewis",
        "ef_dora", "em_alex", "em_santa",
        "ff_siwis",
        "hf_alpha", "hf_beta", "hm_omega", "hm_psi",
        "if_sara", "im_nicola",
        "jf_alpha", "jf_gongitsune", "jf_nezumi", "jf_tebukuro", "jm_kumo",
        "pf_dora", "pm_alex", "pm_santa",
        "zf_xiaobei", "zf_xiaoni", "zf_xiaoxiao", "zf_xiaoyi", "zm_yunjian", "zm_yunxi", "zm_yunxia",
        "zm_yunyang",
    ]
}
