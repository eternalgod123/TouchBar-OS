<div align="center">

<img src="../assets/touchbar-os-logo.png" width="124" height="124" alt="TouchBar OS Logo" />

# TouchBar OS

**Un système OLED moderne qui redonne vie à la Touch Bar de votre MacBook**
*Refonte open-source approfondie basée sur [MTMR (My TouchBar My Rules)](https://github.com/Toxblh/MTMR)*

<p>
  <a href="../../README.md">🇨🇳 简体中文</a> &nbsp;·&nbsp;
  <a href="README.en.md">🇺🇸 English</a> &nbsp;·&nbsp;
  <strong>🇫🇷 Français</strong>
</p>

<p>
  <a href="../../RELEASE_NOTES_v2.1.md"><img src="https://img.shields.io/badge/Version-v2.1.0-0a84ff?style=for-the-badge" alt="Version v2.1.0" /></a>
  <a href="https://github.com/Toxblh/MTMR"><img src="https://img.shields.io/badge/Bas%C3%A9%20sur-MTMR%20(MIT)-5e5ce6?style=for-the-badge" alt="Basé sur MTMR" /></a>
  <img src="https://img.shields.io/badge/macOS-13.0%2B%20Apple%20Silicon-1c1c1e?style=for-the-badge" alt="macOS 13+" />
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/Code-Licence%20MIT-30d158?style=for-the-badge" alt="Licence MIT" /></a>
  <a href="../../DISCLAIMER.md"><img src="https://img.shields.io/badge/Binaire-Non--Commercial-ff9f0a?style=for-the-badge" alt="Usage non commercial" /></a>
</p>

</div>

---

> ### Remerciements Open-Source · Upstream Attribution
> **TouchBar OS** est une distribution dérivée indépendante de **[MTMR (My TouchBar My Rules)](https://github.com/Toxblh/MTMR)** (Copyright © 2018 Anton Palgunov / `Toxblh` & contributeurs, Licence MIT). Toutes les mentions originales sont intégralement conservées dans [LICENSE](../../LICENSE) et [NOTICE](../../NOTICE).

## Aperçus matériels réels (`1004 × 30 pt`)

![Barre principale avec Dock en verre Apple et capsule musicale](../assets/basicview-wallpaper-aurora.png)
![Dock secondaire personnalisé en verre dépoli](../assets/secondary-apple-dock.png)
![Barre secondaire de contrôle musical native](../assets/music-secondary-menu.png)
![Barre contextuelle Safari](../assets/contextual-browser-bar.png)

## Points forts de la v2.1
- **Dock flottant en verre style Apple (zéro bordure sombre)** : le défileur natif `AppleTouchBarDockScrollerView` remplace `NSScrollView` pour supprimer définitivement les dégradés sombres de macOS, avec inertie fluide à 60 ips et indicateurs blancs d'applications actives.
- **Capsule musicale pochette floutée & barre de contrôle complète** : fusionne les deux emplacements Dynamic Island pendant la lecture (avec maintien de 10 s après la pause) et s'étend en barre `1004×30` avec curseur tactile.
- **Fonds d'écran OLED, recadreur `33:1` & maintien d'éveil** : 6 thèmes OLED, glisser-déposer + recadrage visuel `2008×60 @2x`, luminosité OLED indépendante et désactivation de la mise en veille automatique de 60 s tant que l'écran principal est allumé.
- **Retour haptique Force Touch multi-impulsions** : 5 profils tactiles (Mécanique, Renforcé, Molette, Personnalisé) et reconnaissance tactile fluide sans faux déclenchements.
- **Compagnons interactifs & barres contextuelles par application** : 4 compagnons intégrés + atelier PNG personnalisé + barres dédiées pour Navigateurs, Finder et lecteurs Vidéo.
- **Console Studio à 6 onglets** : miroir temps réel 1:1, synchronisation instantanée sans redémarrage, connexion via GitHub Token et sauvegarde JSON en un clic.

## Installation rapide (`macOS 13+ · Apple Silicon`)
1. Téléchargez **`TouchBar-OS-2.1.dmg`** (`5.70 Mo`) depuis les Releases (empreinte SHA-256 dans [SHA256SUMS.txt](../../SHA256SUMS.txt)).
2. Glissez **`TouchBar OS.app`** dans `/Applications`.
3. Au premier lancement (version communautaire auto-signée) :
   ```bash
   xattr -cr "/Applications/TouchBar OS.app"
   open "/Applications/TouchBar OS.app"
   ```

## Contribution, Licence & Avertissement
- **Contribuer** : consultez [CONTRIBUTING.md](../../CONTRIBUTING.md), [CODE_OF_CONDUCT.md](../../CODE_OF_CONDUCT.md) et le [Workflow CI](../../.github/workflows/ci.yml).
- **Code source** : sous **[Licence MIT](../../LICENSE)** (crédits MTMR dans [NOTICE](../../NOTICE)).
- **Binaires précompilés & identité visuelle** : les paquets DMG officiels (`TouchBar-OS-*.dmg`) et le logo original `TouchBar OS` sont gratuits pour un usage personnel et non commercial ; toute revente ou redistribution commerciale non autorisée est interdite.
- **Avertissement** : projet indépendant non affilié à Apple Inc., fourni **« TEL QUEL » (AS-IS)**. Voir [DISCLAIMER.md](../../DISCLAIMER.md).
