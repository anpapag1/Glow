// Greek and English. macOS picks: System Settings › Language & Region, for each app too.
import Foundation

private let greek = Bundle.main.preferredLocalizations.first == "el"

func t(_ el: String, _ en: String) -> String { greek ? el : en }
