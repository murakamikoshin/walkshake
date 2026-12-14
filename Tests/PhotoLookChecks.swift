// swiftc App/Walkshake/Engine/PhotoLooks.swift Tests/PhotoLookChecks.swift -o /tmp/looks && /tmp/looks
import Foundation

@main
struct PhotoLookChecks {
    static func main() {
        let all = PhotoLook.catalog
        precondition(all.count == 60 && Set(all.map(\.id)).count == 60)
        precondition(PhotoLook.groups.count == 10 && Set(PhotoLook.groups).count == 10)
        for group in PhotoLook.groups {
            precondition(all.filter { $0.group == group }.count == 6)
        }
        var recipes = Set<String>()
        for look in all {
            let settings = [look.light, look.contrast, look.saturation, look.warmth,
                            look.tint, look.lift, look.vignette, look.glow]
            precondition(recipes.insert("\(look.effect)\(settings)").inserted)
            precondition(!PhotoEdit(look: look).isOriginal)
            precondition(PhotoEdit(look: look, intensity: 0).isOriginal)
            precondition(PhotoEdit(look: look, intensity: 0.29).percent == 29)
        }
        precondition(PhotoEdit().isOriginal)
        print("PhotoLook checks passed (10 groups, 60 unique recipes)")
    }
}
