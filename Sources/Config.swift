import Foundation

enum Config {
    /// Clé Open Charge Map. Laisse vide pour désactiver les noms de bornes (saisie manuelle).
    /// Pour l'activer plus tard : colle la clé entre les guillemets.
    static let ocmApiKey = "2679c9ff-d5dc-4af8-ad1e-ab3668d3cdba"

    /// Clé AFDC (NREL, couvre les États-Unis et le Canada). Si elle est remplie, elle est utilisée en premier.
    static let afdcApiKey = "jkbLgjf7Hh6ntBpWqqQj6kcPJWLwcLw7HJPWKKPC"
}
