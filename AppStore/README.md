# Publication sur l'App Store (Apple TV)

L'app Apple TV partage la fiche App Store de l'app iPhone et iPad : même identifiant de lot
(`dev.rustmusic.ios`), donc achat universel, même nom, même politique de confidentialité, mêmes
avis. Dans App Store Connect, tvOS est une **plateforme de plus** de la fiche RustMusic, avec sa
propre version, ses captures, sa description et sa propre validation.

La fiche iPhone et iPad est décrite dans `rustmusic-ios/AppStore/README.md`.

## Contenu du dossier

| Chemin | Contenu |
| --- | --- |
| `metadata/<langue>/` | Textes propres à la version Apple TV, un fichier par champ : `description`, `promotional_text`, `keywords`, `support_url`, `marketing_url` (et `privacy_url`, commune à la fiche) |
| `screenshots/<fr\|en\|es\|de\|it>/appletv/` | Captures 3840 × 2160 (Apple TV 4K), mode démo, sans habillage |
| `tools/tvicon.swift` | Dessine l'icône en couches et les images Top Shelf : `swift AppStore/tools/tvicon.swift` |
| `ExportOptions.plist` | Envoi du build vers App Store Connect (même réglage que l'iPhone) |

Langues : `fr-FR`, `en-US`, `es-ES`, `de-DE`, `it`.

## 1. Ajouter la plateforme tvOS

App Store Connect › Apps › RustMusic › dans la colonne de gauche, « + » à côté de la plateforme
› **tvOS**. Version : `0.1.0` (celle de `MARKETING_VERSION` dans le projet Apple TV).

Rien à refaire dans « Informations sur l'app » : nom, sous-titre, catégorie, classification par âge,
confidentialité (« aucune donnée collectée ») et prix (gratuit) sont communs à toutes les plateformes.

## 2. Version tvOS 0.1.0

Pour chaque langue, copier les fichiers de `metadata/<langue>/` :

| Champ App Store Connect | Fichier | Limite |
| --- | --- | --- |
| Texte promotionnel | `promotional_text.txt` | 170 |
| Description | `description.txt` | 4000 |
| Mots-clés | `keywords.txt` | 100 |
| URL d'assistance | `support_url.txt` | |
| URL marketing | `marketing_url.txt` | |

**Captures** (Apple TV, glisser-déposer dans l'ordre des numéros) :
`screenshots/<langue>/appletv/01…08` (`<langue>` : `fr`, `en`, `es`, `de` ou `it`).

| N° | Écran |
| --- | --- |
| 01 | Accueil (Écouter), focus sur la reprise |
| 02 | Mix |
| 03 | Albums |
| 04 | Un album |
| 05 | Lecteur plein écran |
| 06 | Paroles synchronisées |
| 07 | Recherche |
| 08 | Réglages › Apparence |

**Build** : choisir le build tvOS envoyé depuis Xcode (étape 4).

## 3. Informations pour la validation (App Review)

- **Connexion requise** : décocher (le mode démo ne demande aucun compte).
- **Coordonnées** : les mêmes que pour l'iPhone.
- **Notes** (à coller telles quelles, en anglais) :

```
RustMusic is a client for RustMusic Server, a free, self-hosted music server that users install on their own NAS or computer (https://rustmusic.dev/en/server). The app only plays music from the user's own server. This is the Apple TV version of the RustMusic iPhone and iPad app (same app record, universal purchase).

To review the app without a server, select "Try the demo" at the bottom of the welcome screen. The app then opens a built-in demo library (34 tracks, 7 albums, generated on the device). No account and no network access are needed, and every feature can be tried with the Siri Remote: home, mixes, library, search, player, lyrics, queue, sleep timer and settings. Press and hold the clickpad on a track, a mix or a home shortcut to see its actions.

Permissions and settings:
- Local network: finds RustMusic servers on the network (Bonjour, _rustmusic._tcp).
- Background audio: music keeps playing when the screen saver starts or the user leaves the app.
- NSAllowsArbitraryLoads: users connect to their own server, usually by its local IP address over plain HTTP (for example http://192.168.1.20:3000). Such addresses cannot have a TLS certificate, so plain HTTP must stay possible.

QR codes shown in Settings (Last.fm, ListenBrainz, privacy policy) only open web pages on the user's phone; the Apple TV itself does not open a browser.
```

## 4. Envoyer le build

Avant chaque envoi : incrémenter `CURRENT_PROJECT_VERSION` (numéro de build) si une version tvOS
a déjà été envoyée. Les numéros de build sont propres à chaque plateforme : ceux de l'iPhone ne
comptent pas.

Depuis Xcode : schéma RustMusic, destination « Any tvOS Device », Product › Archive, puis dans
l'organiseur : Distribute App › App Store Connect › Upload.

En ligne de commande (depuis le dossier `rustmusic-tvos`) :

```bash
xcodebuild -scheme RustMusic -configuration Release -destination 'generic/platform=tvOS' \
  -archivePath build/RustMusic-tvOS.xcarchive -allowProvisioningUpdates archive
xcodebuild -exportArchive -archivePath build/RustMusic-tvOS.xcarchive \
  -exportOptionsPlist AppStore/ExportOptions.plist -exportPath build/export -allowProvisioningUpdates
```

Le build apparaît dans TestFlight (onglet tvOS) après le traitement par Apple (10 à 30 minutes).

## 5. Avant d'appuyer sur « Soumettre »

- [ ] Essayer le build sur une vraie Apple TV via TestFlight (mode démo + vrai serveur)
- [ ] Vérifier sur la vraie Apple TV ce que le simulateur ne montre pas : nom de la sortie HDMI,
      volume d'un appareil du réseau, surface tactile de la Siri Remote
- [ ] Vérifier que « Essayer la démo » est bien visible sans serveur sur le réseau
- [ ] Choisir la publication : manuelle (recommandé pour une première version) ou automatique

## Refaire les captures

Le test `AppStoreScreenshots` parcourt l'app en mode démo et prend les huit captures dans une
langue ; il est sauté tant que `STORE_LANG` n'est pas donné. Depuis le dossier `rustmusic-tvos` :

```bash
mkdir -p /tmp/rustmusic-store
for L in fr en es de it; do
  TEST_RUNNER_STORE_LANG=$L TEST_RUNNER_SCREENSHOT_DIR=/tmp/rustmusic-store \
  xcodebuild -project RustMusic.xcodeproj -scheme RustMusic \
    -destination 'platform=tvOS Simulator,name=Apple TV 4K (4th generation)' \
    -parallel-testing-enabled NO -only-testing:RustMusicUITests/AppStoreScreenshots test
done
```

Puis copier `store-<langue>-<n°>-<écran>.png` vers `screenshots/<langue>/appletv/<n°>-<écran>.png` :

```bash
for L in fr en es de it; do
  mkdir -p AppStore/screenshots/$L/appletv
  for f in /tmp/rustmusic-store/store-$L-*.png; do
    b=$(basename "$f"); cp "$f" "AppStore/screenshots/$L/appletv/${b#store-$L-}"
  done
done
```

Après plusieurs passes d'affilée, l'app peut se figer au lancement (« Timed out while evaluating
UI query ») : redémarrer le simulateur (`xcrun simctl shutdown` puis `boot`) et relancer la langue.
