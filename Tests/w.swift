import CoreGraphics
for w in CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as! [[String: Any]] where w["kCGWindowOwnerName"] as? String == "Curviko" { print(w["kCGWindowBounds"]!, w["kCGWindowIsOnscreen"] ?? 0, w["kCGWindowLayer"]!) }
