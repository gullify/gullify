#!/usr/bin/env python3
"""Exporte l'historique des versions de l'app (app/lib/changelog.dart) en JSON.

La page d'accueil de gullify.app (public/index.php, section « Nouveautés »)
le lit dans public/download/historique.json, monté dans le conteneur : il suit
chaque ./build-app.sh sans reconstruire l'image.

Usage : historique-versions.py <changelog.dart> <sortie.json>

Lit les chaînes Dart entre apostrophes (échappements \\' \\" \\\\ \\n \\$),
concaténées quand elles se suivent ('a ' 'b'). Échoue plutôt que de publier
un historique tronqué.
"""
import json
import re
import sys

ECHAPPES = {"n": "\n", "t": "\t", "'": "'", '"': '"', "\\": "\\", "$": "$"}


def lire_chaine(src, i):
    """Lit une chaîne '...' qui commence à src[i] ; rend (texte, fin)."""
    assert src[i] == "'"
    i += 1
    morceaux = []
    while True:
        c = src[i]
        if c == "\\":
            morceaux.append(ECHAPPES.get(src[i + 1], src[i + 1]))
            i += 2
        elif c == "'":
            return "".join(morceaux), i + 1
        elif c == "\n":
            raise ValueError(f"chaîne non fermée vers le caractère {i}")
        else:
            morceaux.append(c)
            i += 1


def sauter_blancs(src, i):
    while True:
        m = re.compile(r"\s+|//[^\n]*").match(src, i)
        if not m or m.end() == i:
            return i
        i = m.end()


def lire_versions(src):
    versions = []
    for m in re.finditer(r"ReleaseNote\(\s*'([^']+)'\s*,\s*\[", src):
        i = m.end()
        notes = []
        while True:
            i = sauter_blancs(src, i)
            if src[i] == "]":
                break
            texte = ""
            while src[i] == "'":
                morceau, i = lire_chaine(src, i)
                texte += morceau
                i = sauter_blancs(src, i)
            if not texte:
                raise ValueError(f"{m.group(1)} : note illisible vers « {src[i:i + 40]!r} »")
            notes.append(texte)
            if src[i] == ",":
                i += 1
        versions.append({"version": m.group(1), "notes": notes})
    return versions


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    with open(sys.argv[1], encoding="utf-8") as f:
        src = f.read()
    versions = lire_versions(src)
    attendu = src.count("ReleaseNote('")
    if not versions or len(versions) != attendu:
        sys.exit(f"historique : {len(versions)} versions lues sur {attendu}")
    with open(sys.argv[2], "w", encoding="utf-8") as f:
        json.dump(versions, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print(f"historique : {len(versions)} versions → {sys.argv[2]}")


if __name__ == "__main__":
    main()
