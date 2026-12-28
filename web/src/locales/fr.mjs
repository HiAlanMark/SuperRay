export default {
  "seo": {
    "title": "SuperRay — Outil Client Natif de Protocoles Réseau & Routage IP pour iPhone, iPad et Mac",
    "description": "SuperRay est un outil client natif de visualisation de protocoles réseau et de routage fractionné par IP au design iOS 27 / macOS 27 Liquid Glass pour iPhone, iPhone Duo, iPad et Mac. Prend en charge 19 protocoles, l’auto-configuration universelle d’abonnements (Base64, Clash YAML, sing-box JSON, .ovpn, .conf), le VPN Global par Application sur macOS et les règles Clash / Xray. 100 % local et zéro journal.",
    "keywords": "SuperRay, client réseau Apple, outil de routage, VPN par application macOS, split routing IP, VLESS, WireGuard, Hysteria2, IKEv2, OpenVPN, Tor, règles Clash, Xray, Liquid Glass",
    "orgDescription": "Dcom Group Limited est le Fournisseur technologique et l’éditeur logiciel de SuperRay, outil client natif de visualisation de protocoles et de routage pour les plateformes Apple.",
    "featureList": [
      "Outil client 100 % local de visualisation de protocoles et de routage (aucun serveur vendu, utilisez vos propres nœuds)",
      "Interface native iOS 27 et macOS 27 Liquid Glass pour iPhone, iPhone Duo, iPad et Mac",
      "Compatibilité avec 19 protocoles : VLESS, VMess, Trojan, Shadowsocks, Hysteria2, MASQUE, TUIC v5, WireGuard, IKEv2, IPsec, OpenVPN, SSH et Tor (.onion)",
      "Auto-configuration universelle d’abonnements en une étape (URI / Base64, Clash & Mihomo YAML, sing-box JSON, OpenVPN .ovpn, WireGuard .conf, .superray) avec synchronisation automatique des quotas et dates d’expiration",
      "VPN Global par Application sur macOS (cible uniquement les applications choisies et leurs sous-processus)",
      "Routage IP multi-pays avec recommandation automatique et import Xray JSON, Clash YAML et .list",
      "Répartiteur de charge professionnel à 4 stratégies (Round-Robin, Ping minimal 204, Charge minimale, Agrégation parallèle)",
      "Synchronisation iCloud chiffrée AES-256-GCM sans connaissance, verrouillage Face ID / Touch ID et aucune collecte de données",
      "Achat unique sur l’App Store valable sur un maximum de 10 appareils personnels Apple"
    ]
  },
  "nav": {
    "architecture": "Protocoles",
    "features": "Capacités",
    "protocols": "19 Protocoles",
    "macosPro": "macOS",
    "faq": "FAQ",
    "toggleTheme": "Changer de thème clair ou sombre"
  },
  "pages": {
    "navHome": "Accueil",
    "navRouting": "Routage",
    "navPrivacy": "Confidentialité & OSS",
    "navDownload": "Télécharger",
    "devicesStatLabel": "Appareils personnels",
    "zeroLogsStatLabel": "Journaux conservés",
    "transparencyCardTitle": "Confidentialité, Autorisations & Open Source",
    "transparencyCardBody": "Exécution 100 % locale sans compte, transparence complète sur chaque autorisation système Apple et moteur open source intégré.",
    "routePreviewHeading": "Verdict de Routage",
    "macToolCaptureDesc": "Inspectez localement les métadonnées HTTP/HTTPS et les temps de connexion.",
    "macToolSandboxDesc": "Testez tout domaine, CIDR ou application face à vos règles actives.",
    "macToolDnsDesc": "Comparez DoH, DoT et UDP côte à côte pour détecter toute pollution DNS.",
    "macToolQrTitle": "Scan QR à l’Écran",
    "macToolQrDesc": "Importez un code QR directement depuis l’écran du Mac sans caméra.",
    "permissionsHeading": "Transparence des Autorisations Système",
    "permissionsSub": "Chaque autorisation demandée par SuperRay agit strictement en local sur votre appareil.",
    "permissionsList": [
      {
        "name": "NetworkExtension (utun)",
        "scope": "Tunnel Local",
        "desc": "Crée l’interface virtuelle locale afin d’acheminer les paquets selon vos protocoles et règles."
      },
      {
        "name": "Routage Socket par Processus (macOS)",
        "scope": "macOS Facultatif",
        "desc": "Identifie les PID locaux via Darwin libproc pour le VPN par Application sans lire vos données."
      },
      {
        "name": "Caméra & Scan QR Écran",
        "scope": "À la Demande",
        "desc": "Déclenché uniquement lors d’un clic sur Scanner QR. Aucune exécution en arrière-plan ni sauvegarde d’image."
      },
      {
        "name": "Conteneur Privé iCloud",
        "scope": "E2EE Facultatif",
        "desc": "Chiffre localement vos réglages en AES-256-GCM avant synchronisation dans votre iCloud personnel."
      },
      {
        "name": "Face ID / Touch ID",
        "scope": "Secure Enclave",
        "desc": "Authentification locale Apple protégeant les clés masquées et codes QR."
      },
      {
        "name": "Lecture du SSID Wi-Fi",
        "scope": "Automatisation",
        "desc": "Consulté localement uniquement si vous activez la connexion automatique par réseau Wi-Fi."
      }
    ],
    "uiConnected": "Connecté",
    "uiDisconnected": "Déconnecté",
    "uiTapHint": "Cliquez sur le cristal pour activer le tunnel",
    "uiByRegion": "Par Région",
    "uiRegionSub": "Routage automatique selon le pays IP",
    "uiGlobalProxy": "Global",
    "uiDirect": "Direct",
    "uiDownlink": "Réception",
    "uiUplink": "Envoi",
    "uiLiveWaveform": "Trafic en Direct",
    "uiLanDirect": "Réseau Local LAN",
    "uiAdBlock": "Blocage Publicités",
    "uiBypassSelected": "Sélection en Direct",
    "uiProxySelected": "Sélection via Tunnel",
    "uiAutoIpRecommend": "Région IP suggérée (Non imposée)",
    "uiClickFlagsHint": "Cliquez sur les drapeaux à gauche pour simuler la route :",
    "exploreRoutingCta": "Découvrir le Routage",
    "exploreMacCta": "Découvrir macOS Pro",
    "uiControlCenterTitle": "Centre de Contrôle",
    "uiControlCenterSub": "Connexion Silencieuse en 1 Geste",
    "uiTunnelVerdict": "Tunnel (utun)",
    "uiBlockedVerdict": "Bloqué"
  },
  "hero": {
    "badge": "SuperRay v1.0.0",
    "platformsPill": "iPhone · iPad · Mac",
    "titleLead": "Client Natif Multi-Protocole ",
    "titleHighlight": "pour Appareils Apple.",
    "lead": "Connectez et routez vos propres serveurs sur iPhone, iPad et Mac. Outil 100 % local, zéro journal.",
    "toolNoticeTitle": "Outil Client Pur : ",
    "toolNoticeBody": "SuperRay gère uniquement vos connexions et règles locales. Aucun serveur VPN ni transit de trafic n’est vendu ou fourni.",
    "primaryCta": "Télécharger sur l’App Store",
    "secondaryCta": "Fonctionnement",
    "trust1": "Vos Propres Nœuds",
    "trust2": "100 % Local · Zéro Log",
    "trust3": "Jusqu’à 10 Appareils"
  },
  "stage": {
    "interactiveHint": "Cliquez sur la sphère de verre pour tester la connexion",
    "connectedStatus": "Tunnel Actif · Test 38 ms",
    "idleStatus": "Prêt · Cliquez pour Connecter",
    "tabConnect": "Connexion",
    "tabNodes": "Nœuds",
    "tabRouting": "Routage",
    "tabToolbox": "Boîte à Outils",
    "tabSettings": "Réglages",
    "menuBarTitle": "Moniteur Barre des Menus",
    "quotaSample": "Forfait : 128,4 Go / 500 Go",
    "endpointLabel": "Nœud Configuré par l’Utilisateur",
    "perAppLabel": "VPN Global par App sur macOS",
    "toolCapture": "Capture Paquets",
    "toolSandbox": "Bac à Sable Routes",
    "toolDns": "Diagnostic DNS",
    "toolBalancer": "Répartiteur",
    "iconStripLabel": "Icônes officielles iOS 27 & macOS 27 :",
    "iconAutoLight": "Auto / Clair",
    "iconDark": "Sombre",
    "iconBlue": "Bleu Étoilé"
  },
  "arch": {
    "eyebrow": "Architecture Client Transparente",
    "title": "Un Pur Outil Local. Zéro Transit.",
    "subtitle": "Considérez SuperRay comme un client SSH ou un navigateur dédié aux protocoles modernes : la compilation, le chiffrement et le routage s’exécutent exclusivement sur votre appareil Apple.",
    "step1Title": "Client SuperRay (Sur Votre Appareil)",
    "step1Body": "Compile visuellement vos protocoles, pilote Apple NetworkExtension (utun) et le proxy système, applique les bases GeoIP hors ligne et isole les sockets par application sur macOS.",
    "step2Title": "Votre Propre Serveur ou Passerelle",
    "step2Body": "Les paquets chiffrés partent directement de votre iPhone, iPad ou Mac vers le VPS auto-hébergé, la passerelle d’entreprise ou le nœud tiers configuré par vos soins.",
    "step3Title": "Services et Réseaux Cibles",
    "step3Body": "Seuls les pays ou applications ciblés empruntent le tunnel, tandis que votre trafic local conserve sa vitesse directe native.",
    "zeroTitle": "Zéro Transit · Aucun Compte · Zéro Télémétrie :",
    "zeroBody": "Le Fournisseur technologique Dcom Group Limited n’exploite aucun serveur relais et ne collecte, n’analyse ni ne commercialise jamais vos données.",
    "tableHeaders": [
      "Critère",
      "SuperRay (Outil Client Natif)",
      "Services VPN Commerciaux Classiques"
    ],
    "tableRows": [
      [
        "Rôle Principal",
        "Outil logiciel local de visualisation protocolaire et de routage",
        "Abonnement de location de serveurs et relais de trafic"
      ],
      [
        "Origine des Serveurs",
        "100 % configuré par l’utilisateur (VPS personnel, passerelle d’entreprise, URL d’abonnement universel ou URI/QR)",
        "Réseau fermé imposé par le fournisseur"
      ],
      [
        "Protocoles Pris en Charge",
        "19 protocoles + Répartiteur 4 modes + chaînes Multi-Hop",
        "Souvent limité à 1 ou 2 protocoles propriétaires"
      ],
      [
        "Finesse de Routage",
        "Split IP multi-pays, import Xray/Clash et VPN par App sur macOS",
        "Bascule globale rudimentaire"
      ],
      [
        "Confidentialité",
        "Exécution 100 % locale ; aucun octet ne transite par l’éditeur",
        "Tout le trafic traverse l’infrastructure du fournisseur"
      ],
      [
        "Modèle Tarifaire",
        "Achat unique sur l’App Store (jusqu’à 10 appareils personnels)",
        "Facturation mensuelle ou annuelle récurrente"
      ]
    ],
    "workflow": {
      "heading": "Configurez, Équilibrez et Diagnostiquez Visuellement",
      "sub": "Cliquez sur chaque étape pour découvrir comment SuperRay simplifie la création protocolaire, la répartition de charge et le diagnostic.",
      "cards": [
        {
          "key": "create",
          "title": "Abonnements Universels Auto-Configurés & Création Guidée",
          "desc": "Collez n’importe quel lien d’abonnement (Base64, Clash / Mihomo YAML, sing-box JSON, .ovpn, .conf) pour configurer automatiquement vos nœuds et quotas de trafic, scannez un QR code ou créez chacun des 19 protocoles via les vues Basique, Avancée et JSON.",
          "tags": "Abonnements (Clash · sing-box · Base64) · QR · Basic / Advanced / JSON"
        },
        {
          "key": "nodes",
          "title": "Répartiteur de Charge Plat à 4 Modes",
          "desc": "Regroupez plusieurs nœuds directs en un point virtuel haute disponibilité : Round-Robin, Ping minimal Google 204, Charge minimale ou Agrégation parallèle.",
          "tags": "Round-Robin · 204 Least-Ping · Least-Load · Race"
        },
        {
          "key": "diagnosis",
          "title": "Diagnostic de Connexion en 4 Étapes",
          "desc": "Mesure réelle HTTP 204 et isolation précise des pannes : Réseau Local → Résolution DNS → Port Serveur → Handshake Protocolaire.",
          "tags": "Réseau Local → DNS → Port → Handshake"
        }
      ]
    },
    "compareHeading": "Outil Client vs Services VPN Commerciaux"
  },
  "bento": {
    "eyebrow": "Rigueur Technique & Design Apple",
    "title": "La Puissance d’un Outil Pro, la Clarté Naturelle d’iOS 27",
    "subtitle": "Façonné selon le langage Liquid Glass d’iOS 27 et macOS 27 : aide contextuelle limpide pour débuter et boîte à outils réseau complète pour les ingénieurs.",
    "cards": [
      {
        "title": "VPN Global par Application sur macOS & Suite d’Ingénierie",
        "body": "Acheminez uniquement certaines applications macOS choisies (Terminal, Xcode, Cursor ou un navigateur précis ainsi que leurs processus enfants) via le VPN global pendant que le reste du système reste en direct. Inclut une fenêtre adaptative unifiée, un moniteur résident dans la barre des menus, la capture HTTP/HTTPS, un bac à sable de routage, un test DNS et un lecteur QR à l’écran.",
        "tags": [
          "VPN par App macOS",
          "utun / Proxy Système",
          "Capture de Paquets",
          "Barre des Menus",
          "Scan QR Écran"
        ]
      },
      {
        "title": "Routage IP Multi-Pays & Écosystème de Règles Tierces",
        "body": "Détecte automatiquement le pays de votre IP actuelle en tant que suggestion intelligente (sans sélection imposée) avec plus de 240 drapeaux vectoriels 3:2. Importe nativement Xray Routing JSON, Clash YAML / Rule-Providers, listes Surge .list / .conf et liens rapides superray://routing.",
        "tags": [
          "Suggestion IP Locale",
          "Xray JSON",
          "Clash YAML",
          "Listes .list",
          "Mise à jour GeoIP"
        ]
      },
      {
        "title": "Répartiteur de Charge Professionnel à 4 Stratégies",
        "body": "Regroupez plusieurs nœuds directs en un point de terminaison virtuel (architecture plate empêchant toute boucle imbriquée) : Round-Robin, Latence minimale Google generate_204, Charge minimale ou Agrégation parallèle de bande passante.",
        "tags": [
          "Round-Robin",
          "Ping Minimal (204)",
          "Charge Minimale",
          "Agrégation Bande Passante"
        ]
      },
      {
        "title": "Automatisation Réseau & Centre de Contrôle iOS",
        "body": "Définissez des règles automatiques par SSID Wi-Fi, réseau cellulaire et Ethernet filaire sur Mac. Basculez instantanément depuis le Centre de contrôle iOS sans ouvrir l’application dès qu’un nœud valide est prêt.",
        "tags": [
          "Règles par SSID",
          "Cellulaire & Ethernet",
          "Centre de Contrôle ✦",
          "Dynamic Island"
        ]
      },
      {
        "title": "Synchronisation iCloud E2EE & Quotas Personnalisés",
        "body": "Synchronisez vos configurations via chiffrement local AES-256-GCM dans iCloud, verrouillez les secrets et codes QR avec Face ID / Touch ID, partagez proprement via superray:// et suivez vos quotas mensuels par nœud ou abonnement groupé.",
        "tags": [
          "iCloud AES-256-GCM",
          "Verrou Face ID",
          "Partage superray://",
          "Quotas Mensuels"
        ]
      },
      {
        "title": "Adaptation Native à Tous les Écrans Apple & 8 Langues",
        "body": "Conçu nativement pour iPhone (portrait et paysage), iPhone Duo pliable à double volet, iPad et Mac Apple Silicon (< 0,5 % CPU au repos) avec changement instantané parmi 8 langues.",
        "tags": [
          "iPhone & iPhone Duo",
          "iPad Spatial UI",
          "macOS Natif",
          "8 Langues"
        ]
      }
    ]
  },
  "protocols": {
    "eyebrow": "Matrice Protocolaire Universelle",
    "title": "19 Protocoles & Répartiteur",
    "subtitle": "Configurez automatiquement des abonnements complets en un geste (Base64, Clash / Mihomo YAML, sing-box JSON, .ovpn, WireGuard .conf avec suivi des quotas), scannez un code QR par caméra ou à l’écran sur Mac, ou créez chaque nœud manuellement avec bulles d’aide.",
    "groups": [
      {
        "title": "TLS Moderne & Transports Furtifs",
        "desc": "Configuration visuelle pour XTLS-Vision, REALITY, WebSocket, gRPC, HTTPUpgrade et XHTTP.",
        "items": [
          "VLESS (REALITY / Vision)",
          "VMess",
          "Trojan",
          "AnyTLS",
          "ShadowTLS v3"
        ]
      },
      {
        "title": "QUIC & UDP Haute Performance",
        "desc": "Tunnels HTTP/3 et UDP optimisés pour les liaisons longue distance ou sujettes aux pertes.",
        "items": [
          "Hysteria2",
          "MASQUE (HTTP/3)",
          "TUIC v5",
          "WireGuard"
        ]
      },
      {
        "title": "Chiffrements Classiques & Proxies Standards",
        "desc": "Suites AEAD et SS-2022 complètes ainsi que les tunnels standards pour développeurs.",
        "items": [
          "Shadowsocks (AEAD / 2022)",
          "Tunnel SSH",
          "SOCKS5",
          "HTTP / HTTPS"
        ]
      },
      {
        "title": "VPN d’Entreprise & Standards Natifs Apple",
        "desc": "Protocoles passerelles d’entreprise pris en charge sur iPhone, iPad et Mac.",
        "items": [
          "IKEv2",
          "Cisco IPsec",
          "L2TP / IPsec",
          "OpenVPN (UDP / TCP)"
        ]
      },
      {
        "title": "Routage en Oignon & Topologies Avancées",
        "desc": "Réseau anonyme Tor à 3 sauts (.onion) et chaînage multi-sauts.",
        "items": [
          "Tor Onion (.onion)",
          "Chaînes Multi-Hop",
          "Répartiteur 4 Modes"
        ]
      }
    ]
  },
  "licensing": {
    "eyebrow": "Licence Unique et Transparente",
    "title": "Un Seul Achat. Jusqu’à 10 Appareils.",
    "body": "Le tarif sur l’App Store rémunère uniquement l’outil logiciel client : aucun abonnement caché, aucune vente de ligne et aucune création de compte.",
    "bullets": [
      "Débloque iPhone, iPad et Mac sous le même identifiant Apple (jusqu’à 10 appareils personnels)",
      "Vérification cryptographique StoreKit 2 silencieuse en arrière-plan",
      "Notifications de mise à jour respectueuses : Mettre à jour, Ignorer cette version ou Ne plus rappeler",
      "Composants protocolaires intégrés et validés + mise à jour GeoIP hors ligne en un clic"
    ]
  },
  "specs": {
    "heading": "Spécifications Techniques",
    "appNameLabel": "Nom de l’Application",
    "versionLabel": "Version Actuelle",
    "platformsLabel": "Plateformes",
    "languagesLabel": "Langues d’Interface",
    "languagesValue": "8 langues (détection auto, anglais par défaut)",
    "techProviderLabel": "Fournisseur technologique",
    "supportLabel": "Support & Retours",
    "routingFormatsLabel": "Formats de Règles",
    "dataPolicyLabel": "Politique de Données",
    "dataPolicyValue": "100 % Local · Zéro Journal · Aucun Commerce de Données",
    "subFormatsLabel": "Formats d’Abonnement"
  },
  "oss": {
    "outerCaption": "Intègre localement certains composants open source vérifiés pour la compatibilité protocolaire.",
    "buttonLabel": "Mentions Open Source",
    "modalTitle": "Composants Open Source & Remerciements",
    "modalIntro": "Tandis que l’interface, l’adaptation multi-appareils et l’extension réseau système de SuperRay sont développées de manière indépendante, la compatibilité protocolaire sous-jacente intègre et remercie les projets open source suivants :",
    "modalFooter": "Chaque composant est intégré localement et validé avec chaque version de SuperRay pour garantir une stabilité maximale.",
    "items": {
      "xray": "Transport et routage pour VLESS, VMess, Trojan, Shadowsocks, Hysteria2, MASQUE et WireGuard.",
      "quicgo": "Fournit le transport RFC 9000 QUIC 1.3, le handshake 0-RTT et le contrôle de congestion BBR pour le moteur natif TUIC v5 de SuperRay.",
      "utls": "Fournit l’imitation d’empreintes TLS ClientHello et les primitives cryptographiques SSH/AEAD pour les moteurs natifs AnyTLS, ShadowTLS v3, SSH et OpenVPN de SuperRay.",
      "tor": "Routage en oignon à trois sauts et connectivité au réseau .onion.",
      "geodata": "Bases hors ligne de plages IP par pays (GeoIP) et catégories de domaines (GeoSite)."
    }
  },
  "faq": {
    "eyebrow": "Questions Fréquentes",
    "title": "Des Réponses Claires Avant de Commencer",
    "subtitle": "Tout savoir sur la vocation d’outil client de SuperRay, les protocoles pris en charge, le VPN par application sur macOS et la confidentialité.",
    "items": [
      {
        "q": "SuperRay fournit-il des serveurs VPN ou des abonnements de nœuds ?",
        "a": "Non, jamais. SuperRay est exclusivement un outil logiciel client de visualisation protocolaire, de connexion et de routage. Nous ne vendons ni n’exploitons aucun serveur ou service de transit ; vous configurez vos propres serveurs ou accès tiers."
      },
      {
        "q": "SuperRay collecte-t-il ou enregistre-t-il mes données de navigation ?",
        "a": "Jamais. SuperRay fonctionne 100 % localement sur votre appareil sans compte utilisateur. Aucune donnée n’est collectée, stockée, analysée ou revendue. La synchronisation iCloud facultative est chiffrée de bout en bout en AES-256-GCM dans votre espace iCloud personnel."
      },
      {
        "q": "Comment fonctionne le VPN Global par Application sur macOS ?",
        "a": "Sur Mac, vous sélectionnez précisément les applications (et leurs sous-processus) devant emprunter le tunnel chiffré, tandis que toutes les autres applications continuent d’utiliser la connexion directe."
      },
      {
        "q": "Puis-je importer des règles de routage Clash ou Xray ?",
        "a": "Oui. Outre le routage visuel par pays IP, SuperRay importe nativement les fichiers Xray Routing JSON, les règles et rule-providers Clash YAML, les listes Surge .list / .conf et les liens superray://routing."
      },
      {
        "q": "SuperRay peut-il configurer automatiquement mes liens d’abonnement tiers ?",
        "a": "Oui. Collez n’importe quelle URL ou fichier d’abonnement compatible — Base64 multi-protocole, Clash & Mihomo YAML, sing-box JSON, OpenVPN (.ovpn), WireGuard (.conf) ou .superray — et SuperRay extrait automatiquement en local tous les nœuds, le nom du profil (Profile-Title), les quotas de données et l’échéance (Subscription-Userinfo), ainsi que l’actualisation périodique."
      },
      {
        "q": "Comment la latence est-elle mesurée ?",
        "a": "SuperRay privilégie un véritable test URL Google generate_204 à travers le tunnel du protocole (avec repli automatique sur poignée de main TCP) afin d’afficher une latence fidèle à l’usage réel."
      },
      {
        "q": "Combien d’appareils puis-je utiliser avec un seul achat ?",
        "a": "Un achat unique sur l’App Store autorise jusqu’à 10 appareils personnels Apple (iPhone, iPhone Duo, iPad et Mac) sous le même identifiant Apple."
      },
      {
        "q": "L’application indique-t-elle la cause précise en cas d’échec de connexion ?",
        "a": "Oui. SuperRay diagnostique clairement l’origine du problème : hôte injoignable, port fermé, échec TLS ou identifiant invalide."
      },
      {
        "q": "Comment contacter l’assistance ?",
        "a": "Vous pouvez écrire au Fournisseur technologique Dcom Group Limited à l’adresse service@superray.net."
      }
    ]
  },
  "compliance": {
    "title": "Notice sur le Positionnement Client et la Confidentialité",
    "body": "Ce logiciel fournit uniquement des capacités locales de connexion réseau et de routage protocolaire ; il ne fournit aucun nœud, ligne ou service de relais de données. Les serveurs sont configurés par l’utilisateur sans garantie SLA de notre part. Le paiement unique correspond aux frais techniques de l’outil logiciel ; l’application fonctionne localement et ne collecte, ne stocke ni ne commercialise aucune donnée utilisateur. L’utilisateur est seul responsable du respect des lois applicables."
  },
  "footer": {
    "tagline": "Outil client natif de connexion protocolaire et de routage fractionné pour iPhone, iPad et Mac.",
    "colProduct": "Produit",
    "colCompliance": "Confidentialité",
    "colContact": "Support Officiel",
    "licensingLink": "Licence & Spécifications",
    "privacyLink": "Politique de Confidentialité",
    "shortNotice": "Outil client 100 % local : utilisez vos propres nœuds, aucun transit de trafic fourni et aucun journal conservé."
  },
  "privacy": {
    "title": "Politique de Confidentialité & Conditions d’Utilisation",
    "metaDescription": "Politique de confidentialité officielle et conditions d’utilisation de l’outil client SuperRay par le Fournisseur technologique Dcom Group Limited.",
    "updatedLabel": "Entrée en vigueur : Décembre 2026",
    "sections": [
      {
        "h": "1. Vocation du Logiciel (Outil Client Local)",
        "p": "Développé par le Fournisseur technologique Dcom Group Limited, SuperRay est un outil client local pour iOS, iPadOS et macOS. Il ne vend ni n’exploite aucun serveur VPN et n’offre aucune garantie SLA sur des serveurs externes."
      },
      {
        "h": "2. Zéro Collecte de Données",
        "p": "SuperRay fonctionne localement sans compte utilisateur et ne collecte, ne stocke ni ne commercialise jamais votre trafic, vos requêtes DNS, vos adresses IP ou vos identifiants."
      },
      {
        "h": "3. Synchronisation iCloud Chiffrée & Détection de Région IP",
        "p": "La synchronisation facultative chiffre vos données localement en AES-256-GCM dans votre conteneur personnel Apple iCloud. La suggestion de pays IP interroge directement des points de terminaison publics depuis votre appareil."
      },
      {
        "h": "4. Vérification de Licence App Store",
        "p": "Valide l’achat unique (jusqu’à 10 appareils personnels) via les transactions cryptographiques Apple StoreKit 2 et une empreinte matérielle anonyme non réversible."
      },
      {
        "h": "5. Responsabilité de l’Utilisateur",
        "p": "L’achat unique sur l’App Store rémunère exclusivement l’outil logiciel technique. L’utilisateur s’engage à respecter la législation en vigueur."
      }
    ]
  },
  "dl": {
    "title": "Téléchargement & Licence",
    "subtitle": "Téléchargez SuperRay sur l’Apple App Store officiel. Un achat unique débloque iPhone, iPad et Mac sous votre identifiant Apple (jusqu’à 10 appareils), sans abonnement ni création de compte.",
    "storeBtn": "Télécharger sur l’App Store",
    "platforms": [
      {
        "icon": "iphone",
        "name": "iPhone & iPhone Duo",
        "req": "iOS 17.0+ · Prêt pour iOS 27",
        "desc": "Les 19 protocoles, routage IP multi-pays, bascule en 1 geste depuis le Centre de contrôle, scan QR caméra et automatisation Wi-Fi / Cellulaire."
      },
      {
        "icon": "ipad",
        "name": "iPad",
        "req": "iPadOS 17.0+ · Prêt pour iPadOS 27",
        "desc": "Interface double colonne adaptative portrait/paysage, prise en charge de Stage Manager et Split View, répartiteurs et jeux de règles."
      },
      {
        "icon": "mac",
        "name": "Mac",
        "req": "macOS 14.0+ · Apple Silicon",
        "desc": "VPN Global par Application, moniteur de débit et quotas dans la barre des menus, capture de paquets, bac à sable de routes, test DNS et scan QR écran."
      }
    ],
    "rules": [
      {
        "title": "Achat Unique, Zéro Abonnement",
        "desc": "Le prix sur l’App Store couvre uniquement l’outil logiciel client. Aucun prélèvement mensuel ou annuel, ni vente cachée de serveurs."
      },
      {
        "title": "1 Identifiant Apple · Jusqu’à 10 Appareils",
        "desc": "Un seul achat autorise simultanément jusqu’à 10 appareils personnels Apple (iPhone, iPhone Duo, iPad et Mac) connectés au même identifiant Apple."
      },
      {
        "title": "Vérification Silencieuse StoreKit 2",
        "desc": "La licence est vérifiée discrètement en arrière-plan via les transactions chiffrées Apple StoreKit 2, sans fenêtre intrusive au quotidien."
      },
      {
        "title": "Restauration Simple & Mises à Jour Maîtrisées",
        "desc": "En cas de nouvel appareil, touchez Restaurer l’achat. Les notifications de version proposent Mettre à jour, Ignorer cette version ou Ne plus rappeler, avec mise à jour GeoIP indépendante."
      }
    ],
    "stepsHeading": "Démarrer en 3 Étapes",
    "steps": [
      {
        "title": "Installer depuis l’Apple App Store",
        "desc": "Téléchargez SuperRay sur votre iPhone, iPad ou Mac avec votre identifiant Apple."
      },
      {
        "title": "Activation Automatique & Sync iCloud Facultative",
        "desc": "StoreKit 2 active automatiquement votre poste. Activez la synchronisation iCloud chiffrée AES-256-GCM si vous souhaitez partager vos réglages."
      },
      {
        "title": "Importer un Abonnement ou Nœud & Connecter",
        "desc": "Collez une URL d’abonnement (Base64, Clash YAML, sing-box JSON, .ovpn, .conf), scannez un QR ou créez un nœud manuellement, choisissez vos régions de routage IP et connectez-vous en local."
      }
    ]
  }
};
