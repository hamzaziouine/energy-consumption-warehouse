# -*- coding: utf-8 -*-
"""Second pass: restore accents that pass 1 missed (common short words + edge cases)."""

import re
import sys
import io
from pathlib import Path

sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')

ROOT = Path(__file__).resolve().parent.parent / "rapport"
FILES = ["rapport.md", "slides.md", "cheat_sheet.md"]

# Pass 2: high-frequency missed words observed in rendered PDF.
SUBS = {
    "repartis": "répartis", "reparti": "réparti", "repartition": "répartition",
    "instrumentes": "instrumentés", "instrumente": "instrumenté",
    "geographiques": "géographiques", "geographique": "géographique",
    "electricite": "électricité", "electrique": "électrique", "electriques": "électriques",
    "supervise": "supervisé", "supervisee": "supervisée",
    "etant": "étant",
    "Au-dela": "Au-delà",
    "agrege": "agrégé", "agregee": "agrégée",
    "moindre": "moindre",
    "deja": "déjà",
    "fermee": "fermée", "fermees": "fermées",
    "ete": "été",
    "reagissent": "réagissent", "reagit": "réagit",
    "meteo": "météo",
    "simultanement": "simultanément",
    "negocier": "négocier", "negocie": "négocié", "negociation": "négociation",
    "carbone": "carbone",
    "rapporte": "rapporte",
    "perimetre": "périmètre",
    "predictive": "prédictive",
    "complete": "complète", "completes": "complètes",
    "implementes": "implémentés", "implemente": "implémenté",
    "embarques": "embarqués", "embarque": "embarqué",
    "conformement": "conformément",
    "commentes": "commentés", "comment": "commenté", "commentee": "commentée",
    "lectures": "lectures",
    "moteur": "moteur",
    "Cle": "Clé", "Cles": "Clés", "cle": "clé", "cles": "clés",
    "Schema": "Schéma",
    "iterations": "itérations",
    "experimentale": "expérimentale",
    "agreg": "agrég",
    "agregations": "agrégations", "agregation": "agrégation",
    "executor": "executor",  # English keeps no accent
    "stockee": "stockée", "stockes": "stockés",
    "exterieurs": "extérieurs", "exterieur": "extérieur",
    "limitee": "limitée",
    "iteratif": "itératif", "iterative": "itérative",
    "regression": "régression", "regressions": "régressions",
    "donnee": "donnée",
    "applique": "appliqué",
    "echelle": "échelle",
    "consomme": "consomme",  # no accent
    "fournis": "fournis",
    "executor": "executor",
    "Strategie": "Stratégie",
    "experimentalement": "expérimentalement",
    "memoire": "mémoire",
    "calcule": "calculé", "calculee": "calculée",
    "agregat": "agrégat",
    "demarrer": "démarrer", "Demarrer": "Démarrer",
    "telecharger": "télécharger", "Telecharger": "Télécharger",
    "Verifier": "Vérifier", "verifier": "vérifier",
    "lance": "lancé",
    "Generation": "Génération",
    "Annexes": "Annexes",
    "Etablit": "Établit",
    "Annee": "Année",
    "evite": "évite",
    "evitant": "évitant",
    "Spécialite": "Spécialité",  # in case
    "Specialite": "Spécialité",
    "Etablissement": "Établissement",
    "Reduit": "Réduit",
    "preparation": "préparation",
    "lineaires": "linéaires", "lineaire": "linéaire",
    "Pretraitement": "Prétraitement",
    "modelisation": "modélisation",
    "specialise": "spécialisé",
    "agregations": "agrégations",
    "consequence": "conséquence", "consequences": "conséquences",
    "consequent": "conséquent",
    "execution": "exécution",
    "executes": "exécutés", "executions": "exécutions",
    "execute": "exécuté", "executer": "exécuter",
    "executions": "exécutions",
    "ligne": "ligne",  # no
    "modere": "modéré",
    "litterature": "littérature",
    "deborder": "déborder",
    "executor": "executor",
    "supplementaire": "supplémentaire",
    "supplementaires": "supplémentaires",
    "deserialisation": "désérialisation",
    "deserialization": "désérialisation",
    "memes": "mêmes",
    "memes": "mêmes",
    "gerer": "gérer",
    "modalites": "modalités", "modalite": "modalité",
    "categorielle": "catégorielle", "categorielles": "catégorielles",
    "specifique": "spécifique",
    "creux": "creux",
    "creation": "création",
    "tertiaires": "tertiaires",
    "tertiaire": "tertiaire",
    "creneaux": "créneaux", "creneau": "créneau",
    "specifique": "spécifique",
    "Modeles": "Modèles", "modeles": "modèles",
    "intra-2016": "intra-2016",
    "leakage": "leakage",
    "categorie": "catégorie", "categories": "catégories",
    "aout": "août", "Aout": "Août",
    "tertiaires": "tertiaires",
    "ouvres": "ouvrés",
    "interprete": "interprété",
    "compteur": "compteur",
    "Caracteristiques": "Caractéristiques",
    "operationnel": "opérationnel", "operationnelle": "opérationnelle",
    "comparatif": "comparatif",
    "preparation": "préparation",
    "calcule": "calculé",
    "intrinseque": "intrinsèque",
    "modeliser": "modéliser",
    "exterieure": "extérieure",
    "Au-dela": "Au-delà",
    "operationnel": "opérationnel",
    "Mesure": "Mesure",
    "interpretable": "interprétable",
    "decomposition": "décomposition",
    "renforcer": "renforcer",
    "categorie": "catégorie",
    "intra-categorie": "intra-catégorie",
    "categories": "catégories",
    "homogene": "homogène", "homogenes": "homogènes",
    "industriel": "industriel", "industriels": "industriels",
    "industrielle": "industrielle", "industrielles": "industrielles",
    "industries": "industries",
    "appartiennent": "appartiennent",
    "estime": "estimé",
    "systematiquement": "systématiquement",
    "candidats": "candidats",
    "ordres": "ordres",
    "majorité": "majorité",
    "majorite": "majorité",
    "atypiques": "atypiques",
    "performant": "performant",
    "sous-performant": "sous-performant",
    "reelle": "réelle", "reels": "réels", "reel": "réel",
    "reflete": "reflète",
    "defaillante": "défaillante",
    "equipement": "équipement",
    "exporter": "exporter",
    "consommable": "consommable",
    "extraite": "extraite",
    "saisonnalite": "saisonnalité",
    "graphique": "graphique",
    "graphiques": "graphiques",
    "tendances": "tendances",
    "batimentaire": "bâtimentaire",
    "tempete": "tempête",
    "modelees": "modélées",
    "Conclusion": "Conclusion",
    "concevoir": "concevoir",
    "concu": "conçu",
    "concue": "conçue",
    "Cross-validation": "Cross-validation",
    "remplacer": "remplacer",
    "fenetre": "fenêtre",
    "glissante": "glissante",
    "estimation": "estimation",
    "generalisation": "généralisation",
    "specialises": "spécialisés", "specialise": "spécialisé",
    "automatise": "automatisé",
    "Streaming": "Streaming",
    "Demarrage": "Démarrage",
    "Re-bootstrap": "Re-bootstrap",
    "Orchestrateur": "Orchestrateur",
    "sequentiel": "séquentiel",
    "Compaction": "Compaction",
    "majeure": "majeure",
    "Bundling": "Bundling",
    "Notebook": "Notebook",
    "Captures": "Captures",
    "Runbook": "Runbook",
    "Audit": "Audit",
    "pre-execution": "pré-exécution",
    "corriges": "corrigés",
    "Telecharger": "Télécharger",
    "Demarrer": "Démarrer",
    "Attendre": "Attendre",
    "lancer": "lancer",
    "Verifier": "Vérifier",
    "Copier": "Copier",
    "artefacts": "artefacts",
    "complet": "complet",
    "Entrainement": "Entraînement",
    "incontournable": "incontournable",
    "Optionnel": "Optionnel",
    "Importer": "Importer",
    "visualiser": "visualiser",
    "interactifs": "interactifs",
    "Generation": "Génération",
    "References": "Références",
    "Documentation": "Documentation",
    "Manual": "Manual",
    "Constraints": "Constraints",
    "Programming": "Programming",
    "Guide": "Guide",
    "Competition": "Compétition",
    "support": "support",
    "cours": "cours",
    "Environment": "Environment",
    "matieres": "matières",
    # Common preposition "a" → "à" — ONLY when standalone (very risky but high impact)
    # We'll use very specific surrounding context to avoid breaking verb "a"
    # Skip for now — too risky
}

def apply_subs(text: str) -> tuple[str, int]:
    n = 0
    for src, dst in SUBS.items():
        if src == dst:
            continue
        pattern = r'\b' + re.escape(src) + r'\b'
        new_text, count = re.subn(pattern, dst, text)
        if count > 0:
            text = new_text
            n += count
    return text, n


def main() -> int:
    total = 0
    for f in FILES:
        path = ROOT / f
        if not path.exists():
            continue
        original = path.read_text(encoding='utf-8')
        updated, count = apply_subs(original)
        if count > 0:
            path.write_text(updated, encoding='utf-8')
            total += count
            print(f"  {f}: +{count} more accent restorations")
        else:
            print(f"  {f}: clean")
    print(f"\nPass 2 total: {total} restorations")
    return 0


if __name__ == "__main__":
    sys.exit(main())
