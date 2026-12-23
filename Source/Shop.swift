enum ShopItem: String, CaseIterable {
  // Raw values are saved in journey.v1. Changing their order never resets purchases.
  case santa, sailor, beanie, crown, straw
  case lagoon, sunset, aurora, honey, midnight
  case snack

  static let hats: [ShopItem] = allCases.filter(\.isHat)
  static let colors: [ShopItem] = allCases.filter(\.isColor)
  static let snackXP = Int(SeaSnackXP)

  var title: String {
    switch self {
    case .santa: return "Santa hat"
    case .sailor: return "Sailor cap"
    case .beanie: return "Coral beanie"
    case .crown: return "Royal crown"
    case .straw: return "Straw hat"
    case .lagoon: return "Lagoon"
    case .sunset: return "Sunset"
    case .aurora: return "Aurora"
    case .honey: return "Honey"
    case .midnight: return "Midnight"
    case .snack: return "XP snack"
    }
  }
  var price: Int { Int(seaClassic(Int32(Self.allCases.firstIndex(of: self)!))) }
  var isHat: Bool {
    switch self {
    case .santa, .sailor, .beanie, .crown, .straw: return true
    case .lagoon, .sunset, .aurora, .honey, .midnight, .snack: return false
    }
  }
  var isColor: Bool { self != .snack && !isHat }
}
