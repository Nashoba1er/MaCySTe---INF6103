# MaCySTe — Attaques et défenses INF6103

> Projet de session — INF6103 Cybersécurité des infrastructures critiques  
> École Polytechnique de Montréal — Automne 2026  
> Groupe 10 : Nathan Fradet, Antoine Dumont, Michael Panov

Ce dépôt contient les scripts d'attaque et les modifications de configuration
développés dans le cadre du projet de session, réalisé sur le banc d'essai
[MaCySTe](https://github.com/CRACK-MCR/MaCySTe) (Maritime Cybersecurity
Testbed).

---

## Contexte

MaCySTe est un banc d'essai hybride simulation/émulation d'un navire, développé
par l'Université de Gênes. Il reproduit les protocoles réels utilisés à bord :
NMEA 0183 (en multicast UDP), ASTERIX CAT-240 (radar), et Modbus TCP (PLC).

Notre projet exploite deux vulnérabilités principales :

1. **Absence d'authentification sur le flux AIS** (NMEA/multicast UDP) —
   n'importe quel hôte du réseau Bridge peut injecter des trames sans être
   détecté.
2. **Absence de validation croisée sur la position GPS (PNT)** — le GPS
   alimente directement l'ECDIS et l'autopilote sans second canal de
   vérification obligatoire.

---

## Structure du dépôt

```
.
├── attacks/
│   ├── __init__.py          # Classe de base Attack et AttackParameter
│   ├── asterix.py           # DoS Radar ASTERIX CAT-240
│   ├── heading.py           # Injection de cap (trame HDT)
│   ├── ais_spoof.py         # AIS Spoofing (faux navire unique)
│   ├── poly.py              # POLY Spoof (flotte fictive "POLY")
│   └── position.py          # Injection de position GPS (trame RMC)
└── defense/
    ├── opencpn/
    │   ├── Containerfile    # Image OpenCPN modifiée avec pare-feu iptables
    │   └── entrypoint.sh    # Script d'entrée : configure le pare-feu au démarrage
    └── pods/
        └── opencpn/
            └── pod.yaml     # Configuration du pod OpenCPN avec ALLOWED_IPS
```

---

## Attaques

Toutes les attaques héritent de la classe `Attack` définie dans `attacks/__init__.py`
et s'intègrent dans l'interface d'attaque de MaCySTe. Les deux premières étaient
fournies par MaCySTe comme exemples ; les trois suivantes ont été développées par
nos soins.

### 1. DoS Radar ASTERIX — `asterix.py`

Sature l'afficheur radar PPI en injectant des paquets ASTERIX CAT-240 avec des
échos vidéo à valeur maximale (`0xFF`) sur toute l'azimuth (0–360°).

**Paramètres :**
| Paramètre | Description | Défaut |
|---|---|---|
| `range_nm` | Portée à obscurcir (milles nautiques) | 12.0 |
| `injection_hz` | Fréquence d'injection (Hz) | 5.0 |

**Impact :** Perte totale de la vue radar. Le navigateur ne peut plus détecter
les obstacles réels.

**Référence :** Longo et al., *Attacking (and Defending) the Maritime Radar
System*, IEEE TIFS, 2023.

---

### 2. Injection de cap — `heading.py`

Injecte des trames NMEA `HDT` (Heading True) dans l'INS pour fausser le cap
perçu par l'autopilote.

**Paramètres :**
| Paramètre | Description | Défaut |
|---|---|---|
| `heading_to_inject` | Cap à injecter (degrés, 0–359) | — (requis) |
| `injection_hz` | Fréquence d'injection (Hz) | 1.0 |

**Impact :** L'autopilote en mode heading-hold tente de corriger vers un cap
erroné. Attaque discrète : pas d'alarme visible pour l'équipage.

---

### 3. AIS Spoofing — `ais_spoof.py`

Injecte un faux navire AIS (Message Type 1) dans le flux consommé par l'ECDIS
(OpenCPN). Contrairement à l'attaque GPS, cette attaque cible un navire tiers
fictif, pas la position propre du navire.

**Paramètres :**
| Paramètre | Description | Défaut |
|---|---|---|
| `mmsi` | MMSI du navire fictif | 123456789 |
| `lat` | Latitude (degrés décimaux) | 45.5088 |
| `lon` | Longitude (degrés décimaux) | -73.5878 |
| `sog` | Vitesse sur le fond (nœuds) | 10.0 |
| `cog` | Cap sur le fond (degrés) | 90.0 |
| `injection_hz` | Fréquence d'injection (Hz) | 1.0 |

**Impact :** Un navire fantôme apparaît sur l'ECDIS, indiscernable d'une cible
réelle. Peut déclencher de fausses alertes de collision.

---

### 4. POLY Spoof — `poly.py`

Extension du spoofing AIS : injecte simultanément 21 faux navires dont les
positions forment le mot « POLY » sur la carte ECDIS.

**Paramètres :**
| Paramètre | Description | Défaut |
|---|---|---|
| `origin_lat` | Latitude de l'origine de la grille | 45.5088 |
| `origin_lon` | Longitude de l'origine de la grille | -73.5878 |
| `lat_step` | Pas latitudinal par unité de grille | 0.0005 |
| `lon_step` | Pas longitudinal par unité de grille | 0.0005 |

**Impact :** Démontre l'absence de limite au nombre de cibles AIS injectables
et la facilité de manipulation visuelle de l'ECDIS.

---

### 5. Injection de position GPS — `position.py`

Injecte des trames NMEA `RMC` (Recommended Minimum Navigation Information)
pour déplacer la position propre du navire dans l'INS.

*Implémenté par Lucas Moura, Universidade Federal de Itajubá, 2025. Adapté
pour des coordonnées en virgule flottante précises.*

**Paramètres :**
| Paramètre | Description | Défaut |
|---|---|---|
| `latitude` | Latitude cible (degrés décimaux) | 44.3676 |
| `longitude` | Longitude cible (degrés décimaux) | 8.9348 |
| `sog` | Vitesse sur le fond (nœuds) | 10.0 |
| `injection_hz` | Fréquence d'injection (Hz) | 1.0 |

**Impact :** L'ECDIS et l'autopilote croient que le navire se trouve à une
position arbitraire. Peut provoquer une déviation de route sans alarme.

---

## Défense — Pare-feu par liste blanche IP

### Principe

Les attaques NMEA et ASTERIX fonctionnent en injectant des paquets sur les
groupes multicast du réseau Bridge. Les adresses IP de tous les équipements
légitimes du navire étant connues, on peut configurer un pare-feu `iptables`
sur chaque composante abonnée aux multicasts pour n'accepter que les paquets
provenant de ces adresses.

> **Note :** Il n'existe pas de point d'entrée unique sur un réseau multicast.
> La règle de filtrage doit donc être appliquée **sur chaque composante
> abonnée**, et non sur un nœud central.

### Mise en œuvre

La défense est implémentée sur le conteneur OpenCPN (ECDIS) à titre
d'exemple. Elle est généralisable à toute composante abonnée aux multicasts
NMEA et ASTERIX.

**`defense/opencpn/Containerfile`** — Construit l'image OpenCPN en ajoutant
`iptables` et en intégrant le script `entrypoint.sh`.

**`defense/opencpn/entrypoint.sh`** — Au démarrage du conteneur, configure
les règles `iptables` :
- Autorise uniquement les paquets multicast provenant des IPs listées dans
  `NMEA_ALLOWED_IPS` et `ASTERIX_ALLOWED_IPS`.
- Bloque tout autre trafic vers les ports multicast concernés.

**`defense/pods/opencpn/pod.yaml`** — Configure le pod Podman d'OpenCPN avec
les variables d'environnement `NMEA_ALLOWED_IPS` et `ASTERIX_ALLOWED_IPS`
contenant les IPs des composantes légitimes du réseau Bridge.

```yaml
# Extrait — IPs autorisées (réseau Bridge de MaCySTe)
NMEA_ALLOWED_IPS: "10.1.5.2 10.1.5.3 10.1.5.4 10.1.5.5 10.1.5.6
                   10.1.5.7 10.1.5.8 10.1.5.10 10.1.5.12 10.1.5.13 10.1.5.16"
```

### Limitations

- Cette défense protège contre les injections depuis des hôtes **extérieurs
  au réseau Bridge**. Elle ne couvre pas le cas d'un composant légitime
  compromis (modèle Person-on-the-Side).
- Pour une défense complète, il faudrait combiner ce pare-feu avec un IDS
  analysant la sémantique des trames (cohérence AIS/radar, MMSI inconnus,
  fréquences anormales).

---

## Intégration dans MaCySTe

Les scripts d'attaque sont conçus pour s'intégrer dans le scénario
`attacker_siem` de MaCySTe. Chaque fichier dans `attacks/` correspond à une
attaque enregistrée dans l'interface GUI d'attaque.

Pour ajouter une attaque à MaCySTe, placer le fichier dans
`MaCySTe/src/containers/malware/attacks/` et redémarrer le conteneur
`malware`.

---

## Références

```
[1] G. Longo et al., "MaCySTe: A virtual testbed for maritime cybersecurity,"
    SoftwareX, vol. 23, 2023.

[2] A. Oruc, V. Gkioulos, S. Katsikas, "Towards a Cyber-Physical Range for
    the Integrated Navigation System (INS)," J. Mar. Sci. Eng., 10(1):107, 2022.

[3] F. Sicard, E. Hotellier, J. Francq, "An Industrial Control System Physical
    Testbed for Naval Defense Cybersecurity Research," IEEE EuroS&PW, 2022.

[4] V. Bolbot et al., "Developments and research directions in maritime
    cybersecurity," Int. J. Crit. Infrastruct. Prot., vol. 39, 2022.

[5] C. Hemminghaus, J. Bauer, E. Padilla, "BRAT: A BRidge Attack Tool for
    Cyber Security Assessments of Maritime Systems," TransNav, 2021.

[6] T. Miller et al., "Artificial Intelligence in Maritime Cybersecurity,"
    Electronics, 14(9):1844, 2025.

[7] R. Cichocki, T. Neumann, "Cybersecurity challenges and vulnerabilities
    of the automatic identification system in maritime transport,"
    Archives of Transport, vol. 77, pp. 27–43, 2026.

[8] MaCySTe Reference Manual. https://crack-mcr.github.io/MaCySTe
```

---

## Licence

Ce projet est distribué sous licence
[Creative Commons BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/).
