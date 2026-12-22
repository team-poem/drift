enum ShopItem: String, CaseIterable {
  // Raw values are saved in journey.v1. Changing their order never resets purchases.
  case santa, sailor, beanie, crown, straw
  case lagoon, sunset, aurora, honey, midnight
  case snack

  static let hats: [ShopItem] = allCases.filter(\.isHat)
  static let colors: [ShopItem] = allCases.filter(\.isColor)
  static let snackXP = 15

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
  var price: Int {
    switch self {
    case .santa: return 3
    case .sailor: return 5
    case .beanie: return 8
    case .crown: return 12
    case .straw: return 7
    case .lagoon: return 6
    case .sunset: return 10
    case .aurora: return 12
    case .honey: return 7
    case .midnight: return 9
    case .snack: return 4
    }
  }
  var isHat: Bool {
    switch self {
    case .santa, .sailor, .beanie, .crown, .straw: return true
    case .lagoon, .sunset, .aurora, .honey, .midnight, .snack: return false
    }
  }
  var isColor: Bool { self != .snack && !isHat }
}
