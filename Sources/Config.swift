import Foundation

enum Config {
    /// Clé Open Charge Map. Laisse vide pour désactiver les noms de bornes (saisie manuelle).
    /// Pour l'activer plus tard : colle la clé entre les guillemets.
    static let ocmApiKey = ""

    /// Clé AFDC (NREL, couvre les États-Unis et le Canada). Si elle est remplie, elle est utilisée en premier.
    static let afdcApiKey = "jkbLgjf7Hh6ntBpWqqQj6kcPJWLwcLw7HJPWKKPC"
}
