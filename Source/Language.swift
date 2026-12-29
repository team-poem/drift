import AppKit

// Presentation only. Never translate a provider ID, save key, or a user-entered name.
enum DriftLanguage {
  private(set) static var korean = false
  static func load(_ prefs: UserDefaults) {
    #if DRIFT_TEST
      let fallback = false
    #else
      let fallback = Locale.preferredLanguages.first?.hasPrefix("ko") == true
    #endif
    korean = prefs.string(forKey: "interfaceLanguage").map { $0 == "ko" } ?? fallback
  }
  static func setKorean(_ enabled: Bool, prefs: UserDefaults) {
    prefs.set(enabled ? "ko" : "en", forKey: "interfaceLanguage")
    korean = enabled
  }
}

@inline(__always) func tr(_ english: String, _ korean: String) -> String {
  DriftLanguage.korean ? korean : english
}

func speciesName(_ index: Int) -> String { local(species[index]) }
func regionName(_ index: Int) -> String {
  let sea = Journey.seas[index]
  return String(cString: DriftLanguage.korean ? sea.koName : sea.name)
}
func regionStroke(_ index: Int) -> String {
  let sea = Journey.seas[index]
  return String(cString: DriftLanguage.korean ? sea.koStroke : sea.stroke)
}
func creatureName(_ index: Int) -> String { local(Journey.creatures[index]) }
func stageName(_ index: Int, _ kind: Int) -> String {
  String(cString: growthTitle(Int32(kind), Int32(index), DriftLanguage.korean ? 1 : 0))
}
func seaName(_ index: Int) -> String { local(Journey.routes[index]) }
func local(_ value: String) -> String {
  guard DriftLanguage.korean else { return value }
  if value.hasSuffix(" · Encore") {
    return local(String(value.dropLast(" · Encore".count))) + " · 앙코르"
  }
  return koreanNames[value] ?? value
}
private let koreanNames: [String: String] = [
  "Overview": "요약", "Whale": "고래", "Journey": "여정", "Tokens": "토큰", "Play": "놀이", "Shop": "상점",
  "Map": "지도",
  "Natural growth": "자연스럽게 성장", "Compact growth": "작게 성장",
  "Fixed size": "크기 고정", "Forever baby": "항상 새끼 고래",
  "Humpback": "혹등고래", "Orca": "범고래", "Sperm whale": "향유고래", "Beluga": "벨루가",
  "Great white": "백상아리", "Whale shark": "고래상어",
  "Calf": "새끼", "Juvenile": "유년기", "Adult": "성체", "Elder": "엘더", "Mythic": "신화",
  "Ocean": "대양", "Abyss": "심연", "Arctic": "북극", "Coral": "산호", "Cosmic": "우주", "Spectral": "유령",
  "Shallow Waters": "얕은 바다", "Coral Reef": "산호초", "Open Ocean": "대양", "Frozen Sea": "얼어붙은 바다",
  "Midnight Zone": "심해", "Hydrothermal Vents": "열수 분출구", "Astral Ocean": "별빛 바다",
  "Jellyfish": "해파리", "Sea turtle": "바다거북", "Manta ray": "만타가오리", "Clownfish": "흰동가리",
  "Giant squid": "대왕오징어", "Anglerfish": "아귀", "Nautilus": "앵무조개",
  "Breach": "브리칭", "Tail smash": "꼬리 내리치기", "Fluke dive": "꼬리 들고 잠수", "Bubble roll": "물방울 회전",
  "Ambush leap": "기습 점프", "Filter sweep": "플랑크톤 훑기",
  "Bubble ring": "물방울 고리", "Tail slap": "꼬리치기", "Belly roll": "배 보이며 돌기",
  "Orbit pointer": "포인터 맴돌기",
  "Twisting breach": "회전 브리칭", "Fish parade": "물고기 행진", "Whale song ♫": "고래의 노래 ♫",
  "Calf duet": "새끼와 춤추기",
  "Bubble trail": "물방울 꼬리", "Pup duet": "새끼와 춤추기",
  "Other": "기타", "Focus": "집중", "Catch": "먹이 포획", "Fish Hunt": "먹이 사냥", "Activity": "활동",
  "AI tools": "AI 도구",
  "XP snack": "경험치 간식", "Santa hat": "산타 모자", "Sailor cap": "선원 모자", "Coral beanie": "산호 비니",
  "Royal crown": "보석 왕관", "Straw hat": "밀짚모자", "Lagoon": "라군", "Sunset": "노을",
  "Aurora": "오로라", "Honey": "꿀빛", "Midnight": "한밤",
  "First 100 km": "첫 100km", "Seven days at sea": "바다에서 보낸 일주일", "Ten focus sessions": "집중 10회",
  "Seven seas": "일곱 바다", "Best friends": "단짝 친구", "A hundred days together": "함께한 100일",
  "Species": "종류", "Color": "색상", "Size": "크기", "Opacity": "불투명도", "Nearby life": "주변 생물",
  "Swim path": "유영 경로", "Base speed": "기본 속도", "After crossing": "화면 끝에서", "While typing": "입력 중",
  "Natural": "기본", "Jade": "비취", "Lilac": "라일락", "Glacier": "빙하",
  "While charging": "전원 연결 시", "Always": "항상", "Never": "표시 안 함", "Bottom": "하단",
  "Near the bottom": "하단 근처", "Top": "상단", "Free swim": "자유 유영",
  "Slow  ×0.65": "느리게  ×0.65", "Normal  ×1": "보통  ×1", "Fast  ×1.4": "빠르게  ×1.4",
  "Turn back": "바로 돌아가기", "Rest for 10 seconds": "10초 쉬기", "Rest for a minute": "1분 쉬기",
  "Rest for 3 minutes": "3분 쉬기", "Rest for 10 minutes": "10분 쉬기",
  "Keep swimming": "계속 헤엄치기", "Fade": "흐리게", "Dive": "잠수",
]

func habitatFoodName(_ region: Int) -> String {
  let sea = Journey.seas[region]
  return String(cString: DriftLanguage.korean ? sea.koFood : sea.food)
}
