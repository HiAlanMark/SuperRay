export default {
  "seo": {
    "title": "SuperRay — Herramienta Cliente Nativa de Protocolos y Enrutamiento IP para iPhone, iPad y Mac",
    "description": "SuperRay es una herramienta cliente nativa de visualización de protocolos de red y enrutamiento dividido por IP con diseño Liquid Glass de iOS 27 / macOS 27 para iPhone, iPhone Duo, iPad y Mac. Compatible con 19 protocolos, autoconfiguración universal de suscripciones (Base64, Clash YAML, sing-box JSON, .ovpn, .conf), VPN Global por App en macOS y reglas Clash / Xray. 100% local y cero registros.",
    "keywords": "SuperRay, cliente de red Apple, herramienta de enrutamiento, VPN por aplicación macOS, split routing IP, VLESS, WireGuard, Hysteria2, IKEv2, OpenVPN, Tor, reglas Clash, Xray, Liquid Glass",
    "orgDescription": "Dcom Group Limited es el Proveedor tecnológico y desarrollador de software de SuperRay, herramienta cliente nativa de visualización de protocolos y enrutamiento para dispositivos Apple.",
    "featureList": [
      "Herramienta cliente 100% local de visualización de protocolos y enrutamiento (use sus propios servidores; no vendemos nodos)",
      "Interfaz nativa iOS 27 y macOS 27 Liquid Glass para iPhone, iPhone Duo, iPad y Mac",
      "Soporte para 19 protocolos: VLESS, VMess, Trojan, Shadowsocks, Hysteria2, MASQUE, TUIC v5, WireGuard, IKEv2, IPsec, OpenVPN, SSH y Tor (.onion)",
      "Autoconfiguración universal de suscripciones en un paso (URI / Base64, Clash y Mihomo YAML, sing-box JSON, OpenVPN .ovpn, WireGuard .conf, .superray) con sincronización automática de cuotas y vencimiento",
      "VPN Global por Aplicación en macOS (enruta exclusivamente las apps elegidas y sus subprocesos)",
      "Enrutamiento dividido por IP multipaís con detección automática e importación de Xray JSON, Clash YAML y .list",
      "Balanceador de carga profesional de 4 estrategias (Round-Robin, Menor Ping 204, Menor Carga, Agregación de Ancho de Banda)",
      "Sincronización iCloud cifrada AES-256-GCM de conocimiento cero, bloqueo Face ID / Touch ID y cero recopilación de datos",
      "Compra única en App Store válida hasta en 10 dispositivos personales Apple"
    ]
  },
  "nav": {
    "architecture": "Protocolos",
    "features": "Funciones",
    "protocols": "19 Protocolos",
    "macosPro": "macOS",
    "faq": "FAQ",
    "toggleTheme": "Cambiar tema claro u oscuro"
  },
  "pages": {
    "navHome": "Inicio",
    "navRouting": "Enrutamiento",
    "navPrivacy": "Privacidad y OSS",
    "navDownload": "Descargar",
    "devicesStatLabel": "Dispositivos personales",
    "zeroLogsStatLabel": "Registros guardados",
    "transparencyCardTitle": "Privacidad, Permisos y Código Abierto",
    "transparencyCardBody": "Ejecución 100% local, sin cuentas y transparencia total sobre cada permiso del sistema Apple y motor de código abierto integrado.",
    "routePreviewHeading": "Vista Previa de Ruta",
    "macToolCaptureDesc": "Inspeccione metadatos HTTP/HTTPS y tiempos de respuesta localmente.",
    "macToolSandboxDesc": "Pruebe cualquier dominio, CIDR o app frente a sus reglas activas.",
    "macToolDnsDesc": "Compare respuestas DoH, DoT y UDP para detectar contaminación DNS.",
    "macToolQrTitle": "Escáner QR en Pantalla",
    "macToolQrDesc": "Importe códigos QR directamente desde la pantalla del Mac sin cámara.",
    "permissionsHeading": "Transparencia de Permisos del Sistema",
    "permissionsSub": "Cada permiso solicitado por SuperRay opera estrictamente en su dispositivo para funciones locales.",
    "permissionsList": [
      {
        "name": "NetworkExtension (utun)",
        "scope": "Túnel Local",
        "desc": "Crea la interfaz virtual local para enrutar paquetes según su protocolo y reglas configuradas."
      },
      {
        "name": "Enrutamiento por Proceso (macOS)",
        "scope": "macOS Opcional",
        "desc": "Identifica PIDs locales mediante Darwin libproc para la VPN Global por App sin inspeccionar el contenido."
      },
      {
        "name": "Cámara y Escáner QR en Pantalla",
        "scope": "Bajo Demanda",
        "desc": "Se activa únicamente al pulsar Escanear QR. Nunca corre en segundo plano ni guarda imágenes."
      },
      {
        "name": "Contenedor Privado iCloud",
        "scope": "E2EE Opcional",
        "desc": "Cifra sus ajustes localmente con AES-256-GCM antes de sincronizarlos en su cuenta privada de Apple iCloud."
      },
      {
        "name": "Face ID / Touch ID",
        "scope": "Secure Enclave",
        "desc": "Verificación biométrica local de Apple para desbloquear credenciales ocultas y códigos QR."
      },
      {
        "name": "Lectura de SSID Wi-Fi",
        "scope": "Automatización",
        "desc": "Se consulta localmente solo si configura reglas automáticas por red Wi-Fi."
      }
    ],
    "uiConnected": "Conectado",
    "uiDisconnected": "Desconectado",
    "uiTapHint": "Toque el cristal para alternar el túnel",
    "uiByRegion": "Por Región",
    "uiRegionSub": "Enrutamiento dividido según país IP",
    "uiGlobalProxy": "Global",
    "uiDirect": "Directo",
    "uiDownlink": "Descarga",
    "uiUplink": "Subida",
    "uiLiveWaveform": "Tráfico en Vivo",
    "uiLanDirect": "Red Local LAN",
    "uiAdBlock": "Bloqueo de Anuncios",
    "uiBypassSelected": "Seleccionados Directo",
    "uiProxySelected": "Solo Seleccionados",
    "uiAutoIpRecommend": "País IP sugerido (Nunca forzado)",
    "uiClickFlagsHint": "Pulse las banderas a la izquierda para simular la ruta:",
    "exploreRoutingCta": "Ver Enrutamiento Inteligente",
    "exploreMacCta": "Ver macOS Pro",
    "uiControlCenterTitle": "Centro de Control",
    "uiControlCenterSub": "Conexión Silenciosa en 1 Toque",
    "uiTunnelVerdict": "Túnel (utun)",
    "uiBlockedVerdict": "Bloqueado"
  },
  "hero": {
    "badge": "SuperRay v1.0.0",
    "platformsPill": "iPhone · iPad · Mac",
    "titleLead": "Cliente Nativo de Protocolos ",
    "titleHighlight": "para Dispositivos Apple.",
    "lead": "Conecte y enrute sus propios servidores en iPhone, iPad y Mac. Herramienta 100% local, cero registros.",
    "toolNoticeTitle": "Herramienta Pura: ",
    "toolNoticeBody": "SuperRay solo gestiona conexiones y rutas locales. Nunca vende ni ofrece nodos VPN ni retransmisión de tráfico.",
    "primaryCta": "Descargar en el App Store",
    "secondaryCta": "Cómo Funciona",
    "trust1": "Sus Propios Nodos",
    "trust2": "100% Local · Cero Logs",
    "trust3": "Hasta 10 Dispositivos"
  },
  "stage": {
    "interactiveHint": "Toque la esfera de cristal para probar la animación",
    "connectedStatus": "Túnel Activo · Test 38 ms",
    "idleStatus": "Listo · Toque para Conectar",
    "tabConnect": "Conectar",
    "tabNodes": "Nodos",
    "tabRouting": "Rutas",
    "tabToolbox": "Herramientas",
    "tabSettings": "Ajustes",
    "menuBarTitle": "Monitor en Barra de Menús",
    "quotaSample": "Cuota: 128.4 GB / 500 GB",
    "endpointLabel": "Nodo Configurado por Usuario",
    "perAppLabel": "VPN Global por App en macOS",
    "toolCapture": "Captura HTTP/TLS",
    "toolSandbox": "Sandbox de Rutas",
    "toolDns": "Test DNS",
    "toolBalancer": "Balanceador",
    "iconStripLabel": "Iconos Oficiales iOS 27 y macOS 27:",
    "iconAutoLight": "Auto / Claro",
    "iconDark": "Oscuro",
    "iconBlue": "Azul Estelar"
  },
  "arch": {
    "eyebrow": "Arquitectura Transparente",
    "title": "Herramienta Local Pura. Cero Intermediarios.",
    "subtitle": "Piense en SuperRay como un cliente SSH o un navegador para protocolos modernos: toda compilación, cifrado y decisión de enrutamiento ocurre directamente dentro de su hardware Apple.",
    "step1Title": "Cliente SuperRay (En Su Dispositivo)",
    "step1Body": "Compila parámetros visualmente, gestiona Apple NetworkExtension (utun) y proxies del sistema, evalúa reglas GeoIP offline y aísla sockets por app en macOS.",
    "step2Title": "Su Propio Servidor o Pasarela",
    "step2Body": "Los paquetes cifrados viajan directamente desde su iPhone, iPad o Mac hacia el VPS propio, pasarela corporativa o nodo externo que usted configure.",
    "step3Title": "Servicios y Redes de Destino",
    "step3Body": "Las regiones o aplicaciones seleccionadas usan el túnel, mientras el tráfico local fluye de forma directa a máxima velocidad.",
    "zeroTitle": "Cero Retransmisión · Sin Cuentas · Cero Telemetría:",
    "zeroBody": "El Proveedor tecnológico Dcom Group Limited no opera servidores proxy ni recopila, almacena o comercializa sus datos de red.",
    "tableHeaders": [
      "Dimensión",
      "SuperRay (Herramienta Cliente Nativa)",
      "Servicios VPN Comerciales Tradicionales"
    ],
    "tableRows": [
      [
        "Función Principal",
        "Software local de visualización de protocolos, conexión y enrutamiento",
        "Suscripción de alquiler de servidores y tránsito de datos"
      ],
      [
        "Origen de Nodos",
        "100% configurado por el usuario (VPS propio, empresa, URL de suscripción universal o URI/QR)",
        "Red cerrada propiedad del proveedor"
      ],
      [
        "Cobertura de Protocolos",
        "19 protocolos + Balanceador de 4 modos + cadenas Multi-Hop",
        "Limitado habitualmente a 1 o 2 protocolos"
      ],
      [
        "Precisión de Enrutamiento",
        "Split IP multipaís, reglas Xray/Clash y VPN Global por App en macOS",
        "Interruptor global básico para todo el sistema"
      ],
      [
        "Privacidad de Tráfico",
        "Ejecución 100% local; ningún byte pasa por el desarrollador",
        "Todo el tráfico pasa por servidores del proveedor"
      ],
      [
        "Modelo de Pago",
        "Compra única en App Store (hasta 10 dispositivos personales)",
        "Cuotas recurrentes mensuales o anuales"
      ]
    ],
    "workflow": {
      "heading": "Configure, Balancee y Diagnostique con Claridad Visual",
      "sub": "Seleccione cada paso para previsualizar cómo SuperRay simplifica la creación manual de protocolos, el balanceo y el diagnóstico de red.",
      "cards": [
        {
          "key": "create",
          "title": "Autoconfiguración de Suscripciones y Creación Guiada",
          "desc": "Pegue cualquier enlace de suscripción (Base64, Clash / Mihomo YAML, sing-box JSON, .ovpn, .conf) para configurar nodos y cuotas automáticamente, escanee códigos QR o edite los 19 protocolos en vistas Básica, Avanzada y JSON.",
          "tags": "Suscripciones (Clash · sing-box · Base64) · QR · Basic / Advanced / JSON"
        },
        {
          "key": "nodes",
          "title": "Balanceador Plano de 4 Estrategias",
          "desc": "Agrupe varios nodos directos en un endpoint virtual de alta disponibilidad con Round-Robin, Menor Ping Google 204, Menor Carga o Agregación Concurrente.",
          "tags": "Round-Robin · 204 Least-Ping · Least-Load · Race"
        },
        {
          "key": "diagnosis",
          "title": "Diagnóstico Preciso en 4 Etapas",
          "desc": "Sondeo real HTTP 204 y aislamiento paso a paso de fallos: Red Local → Resolución DNS → Puerto del Servidor → Handshake del Protocolo.",
          "tags": "Red Local → DNS → Puerto → Handshake"
        }
      ]
    },
    "compareHeading": "Herramienta Cliente vs. Servicios VPN Comerciales"
  },
  "bento": {
    "eyebrow": "Ingeniería Profunda y Diseño Apple",
    "title": "Control Profesional de Escritorio con Claridad Instantánea",
    "subtitle": "Diseñado con estética Liquid Glass de iOS 27 y macOS 27: formularios guiados para principiantes y diagnósticos quirúrgicos para ingenieros.",
    "cards": [
      {
        "title": "VPN Global por Aplicación en macOS y Suite de Diagnóstico",
        "body": "Asigne VPN global únicamente a aplicaciones específicas de macOS (Terminal, Xcode, Cursor o navegadores concretos y sus procesos hijos) manteniendo el resto en conexión directa. Incluye ventana adaptativa unificada, monitor residente en la barra de menús, captura de paquetes HTTP/HTTPS, sandbox de rutas, análisis de contaminación DNS y escáner QR en pantalla.",
        "tags": [
          "VPN por App macOS",
          "utun / Proxy Sistema",
          "Captura de Paquetes",
          "Barra de Menús",
          "Escáner QR Pantalla"
        ]
      },
      {
        "title": "Enrutamiento IP Multipaís y Reglas de Terceros",
        "body": "Detecta automáticamente el país de su IP actual como recomendación inteligente (sin selección forzada) junto a más de 240 banderas vectoriales 3:2. Importa directamente Xray Routing JSON, Clash YAML / Rule-Providers, listas Surge .list / .conf y enlaces superray://routing.",
        "tags": [
          "Recomendación IP Local",
          "Xray JSON",
          "Clash YAML",
          "Listas .list",
          "Base GeoIP Actualizable"
        ]
      },
      {
        "title": "Balanceador de Carga Profesional de 4 Estrategias",
        "body": "Combine múltiples nodos directos en un nodo virtual de alta disponibilidad (topología plana sin bucles anidados): Round-Robin, Menor Latencia Google generate_204, Menor Carga o Agregación Concurrente de Ancho de Banda.",
        "tags": [
          "Round-Robin",
          "Menor Ping (204)",
          "Menor Carga",
          "Agregación Concurrente"
        ]
      },
      {
        "title": "Automatización por Escenarios de Red y Centro de Control",
        "body": "Cree políticas automáticas por SSID de Wi-Fi, red móvil y Ethernet por cable en Mac asignando nodos específicos, balanceadores o espera directa. Active o apague al instante desde el Centro de Control de iOS sin abrir la app.",
        "tags": [
          "Reglas por SSID",
          "Móvil y Ethernet",
          "Centro de Control ✦",
          "Dynamic Island"
        ]
      },
      {
        "title": "Sincronización iCloud E2EE y Cuotas Personalizadas",
        "body": "Sincronización entre dispositivos mediante cifrado local AES-256-GCM en iCloud, protección Face ID / Touch ID para credenciales y códigos QR, enlaces seguros superray:// y control mensual de tráfico por nodo o suscripción compartida.",
        "tags": [
          "iCloud AES-256-GCM",
          "Bloqueo Face ID",
          "Compartir superray://",
          "Cuotas de Tráfico"
        ]
      },
      {
        "title": "Adaptación Nativa a Todo el Ecosistema Apple y 8 Idiomas",
        "body": "Optimizado de forma nativa para iPhone (vertical y horizontal), iPhone Duo plegable, iPad y Mac con Apple Silicon (< 0.5% de CPU en reposo), con cambio instantáneo entre 8 idiomas.",
        "tags": [
          "iPhone y iPhone Duo",
          "iPad Spatial UI",
          "macOS Nativo",
          "8 Idiomas"
        ]
      }
    ]
  },
  "protocols": {
    "eyebrow": "Matriz Universal de Protocolos",
    "title": "19 Protocolos y Balanceador",
    "subtitle": "Configure suscripciones completas en un toque (Base64, Clash / Mihomo YAML, sing-box JSON, .ovpn, WireGuard .conf con sincronización de cuota de tráfico), escanee QR por cámara o pantalla en Mac, o cree nodos manualmente con ayuda contextual.",
    "groups": [
      {
        "title": "TLS Moderno y Transportes Avanzados",
        "desc": "Configuración visual completa para XTLS-Vision, REALITY, WebSocket, gRPC, HTTPUpgrade y XHTTP.",
        "items": [
          "VLESS (REALITY / Vision)",
          "VMess",
          "Trojan",
          "AnyTLS",
          "ShadowTLS v3"
        ]
      },
      {
        "title": "QUIC y UDP de Alto Rendimiento",
        "desc": "Túneles HTTP/3 y UDP optimizados para enlaces con pérdida de paquetes o larga distancia.",
        "items": [
          "Hysteria2",
          "MASQUE (HTTP/3)",
          "TUIC v5",
          "WireGuard"
        ]
      },
      {
        "title": "Cifrados Clásicos y Proxies Estándar",
        "desc": "Suites AEAD y SS-2022 completas junto a túneles estándar para desarrollo.",
        "items": [
          "Shadowsocks (AEAD / 2022)",
          "Túnel SSH",
          "SOCKS5",
          "HTTP / HTTPS"
        ]
      },
      {
        "title": "VPN Empresarial y Nativa de Apple",
        "desc": "Compatibilidad corporativa estándar en iPhone, iPad y Mac.",
        "items": [
          "IKEv2",
          "Cisco IPsec",
          "L2TP / IPsec",
          "OpenVPN (UDP / TCP)"
        ]
      },
      {
        "title": "Enrutamiento Cebolla y Topologías Avanzadas",
        "desc": "Red anónima Tor de 3 saltos (.onion) y cadenas de retransmisión multisalto.",
        "items": [
          "Tor Onion (.onion)",
          "Cadenas Multi-Hop",
          "Balanceador 4 Modos"
        ]
      }
    ]
  },
  "licensing": {
    "eyebrow": "Licencia Transparente de Pago Único",
    "title": "Pago Único. Hasta 10 Dispositivos.",
    "body": "El precio de SuperRay corresponde únicamente a la licencia técnica de la herramienta cliente: sin suscripciones ocultas, sin venta de servidores y sin registro de cuentas.",
    "bullets": [
      "Desbloquea iPhone, iPad y Mac bajo su mismo Apple ID (hasta 10 dispositivos personales)",
      "Verificación criptográfica silenciosa en segundo plano con Apple StoreKit 2",
      "Avisos de actualización respetuosos con opciones: Actualizar ahora, Omitir versión o No volver a avisar",
      "Módulos de protocolo integrados y verificados + bases GeoIP actualizables en un toque"
    ]
  },
  "specs": {
    "heading": "Especificaciones Técnicas",
    "appNameLabel": "Nombre de la App",
    "versionLabel": "Versión Actual",
    "platformsLabel": "Plataformas",
    "languagesLabel": "Idiomas",
    "languagesValue": "8 idiomas (ajuste automático, inglés por defecto)",
    "techProviderLabel": "Proveedor tecnológico",
    "supportLabel": "Soporte y Comentarios",
    "routingFormatsLabel": "Formatos de Reglas",
    "dataPolicyLabel": "Política de Datos",
    "dataPolicyValue": "100% Local · Cero Registros · Sin Venta de Datos",
    "subFormatsLabel": "Formatos de Suscripción"
  },
  "oss": {
    "outerCaption": "Integra localmente componentes verificados de código abierto para compatibilidad de protocolos.",
    "buttonLabel": "Avisos de Código Abierto",
    "modalTitle": "Componentes de Código Abierto y Agradecimientos",
    "modalIntro": "Mientras la interfaz cliente, la experiencia multiplataforma y las extensiones de red de SuperRay son de desarrollo propio, la compatibilidad de protocolos subyacente integra y agradece a los siguientes proyectos de código abierto:",
    "modalFooter": "Todos los componentes se integran localmente y se validan junto con cada versión de SuperRay.",
    "items": {
      "xray": "Transporte y enrutamiento para VLESS, VMess, Trojan, Shadowsocks, Hysteria2, MASQUE y WireGuard.",
      "quicgo": "Proporciona transporte RFC 9000 QUIC 1.3, handshake 0-RTT y control de congestión BBR para el motor nativo TUIC v5 de SuperRay.",
      "utls": "Proporciona mimetismo de huellas TLS ClientHello y primitivas criptográficas SSH/AEAD para los motores nativos AnyTLS, ShadowTLS v3, SSH y OpenVPN de SuperRay.",
      "tor": "Circuitos de enrutamiento cebolla de tres saltos y conectividad .onion.",
      "geodata": "Bases de datos offline de rangos IP por país (GeoIP) y categorías de dominios (GeoSite)."
    }
  },
  "faq": {
    "eyebrow": "Preguntas Frecuentes",
    "title": "Todo Claro Antes de Descargar",
    "subtitle": "Respuestas directas sobre el enfoque de herramienta pura de SuperRay, protocolos compatibles, VPN por app en macOS y privacidad.",
    "items": [
      {
        "q": "¿SuperRay incluye o vende servidores VPN o nodos?",
        "a": "No. SuperRay es estrictamente una herramienta cliente de visualización de protocolos, conexión y enrutamiento. Nunca vendemos ni operamos servidores, nodos ni servicios de tránsito de datos; usted utiliza sus propios servidores o endpoints externos."
      },
      {
        "q": "¿SuperRay recopila o almacena mi tráfico o historial?",
        "a": "Jamás. SuperRay funciona 100% localmente en su dispositivo sin cuentas de usuario. No recopilamos, almacenamos, analizamos ni comercializamos ningún dato. La sincronización opcional por iCloud utiliza cifrado AES-256-GCM en su propio contenedor de Apple."
      },
      {
        "q": "¿Cómo funciona la VPN Global por Aplicación en macOS?",
        "a": "En Mac puede elegir aplicaciones concretas (incluyendo sus procesos auxiliares) para que usen el túnel VPN global, mientras el resto de aplicaciones del sistema mantienen su conexión directa."
      },
      {
        "q": "¿Puedo importar reglas de enrutamiento de Clash o Xray?",
        "a": "Sí. SuperRay importa de forma nativa configuraciones Xray Routing JSON, reglas y rule-providers de Clash YAML, listas Surge .list / .conf y enlaces rápidos superray://routing."
      },
      {
        "q": "¿Puede SuperRay configurar automáticamente enlaces de suscripción de terceros?",
        "a": "Sí. Pegue cualquier URL o archivo de suscripción compatible — incluyendo enlaces mixtos Base64, Clash y Mihomo YAML, sing-box JSON, OpenVPN (.ovpn), WireGuard (.conf) o .superray — y SuperRay analizará localmente todos los nodos, extraerá el nombre del grupo (Profile-Title), sincronizará cuotas de tráfico y vencimiento (Subscription-Userinfo) y programará actualizaciones periódicas."
      },
      {
        "q": "¿Cómo mide SuperRay la latencia real?",
        "a": "Prioriza pruebas reales HTTP 204 (Google generate_204) a través del túnel del protocolo con respaldo automático TCP, mostrando milisegundos fieles a la experiencia real."
      },
      {
        "q": "¿Cuántos dispositivos cubre una compra única?",
        "a": "Una sola compra en el App Store autoriza hasta 10 dispositivos personales Apple (iPhone, iPhone Duo, iPad y Mac) asociados a su Apple ID."
      },
      {
        "q": "¿Informa la causa exacta si falla una conexión?",
        "a": "Sí. Diagnostica claramente si el servidor es inalcanzable, el puerto está cerrado, falla el handshake TLS o existe un error de credenciales."
      },
      {
        "q": "¿Cómo contactar con el equipo técnico?",
        "a": "Puede escribir en cualquier momento al Proveedor tecnológico Dcom Group Limited en service@superray.net."
      }
    ]
  },
  "compliance": {
    "title": "Aviso de Posicionamiento como Cliente y Privacidad de Datos",
    "body": "Este software proporciona únicamente capacidades locales de conexión de red y enrutamiento de protocolos; no ofrece nodos, líneas ni servicios de retransmisión de datos. Los servidores son configurados de manera independiente por el usuario sin garantías SLA sobre enlaces externos. El pago único corresponde a la tarifa técnica de la herramienta; el software se ejecuta localmente y jamás recopila, almacena ni comercializa datos del usuario. El usuario es el único responsable del cumplimiento legal."
  },
  "footer": {
    "tagline": "Herramienta cliente nativa de conexión de protocolos y enrutamiento dividido para iPhone, iPad y Mac.",
    "colProduct": "Producto",
    "colCompliance": "Privacidad y Avisos",
    "colContact": "Soporte Oficial",
    "licensingLink": "Licencia y Especificaciones",
    "privacyLink": "Política de Privacidad y Términos",
    "shortNotice": "Herramienta cliente 100 % local: use sus propios nodos, sin retransmisión de tráfico y cero registros almacenados."
  },
  "privacy": {
    "title": "Política de Privacidad y Términos de Uso",
    "metaDescription": "Política de privacidad oficial y términos de uso de la herramienta cliente SuperRay por el Proveedor tecnológico Dcom Group Limited.",
    "updatedLabel": "Fecha de entrada en vigor: Diciembre de 2026",
    "sections": [
      {
        "h": "1. Naturaleza del Software (Herramienta Cliente Local)",
        "p": "SuperRay, desarrollado por el Proveedor tecnológico Dcom Group Limited, es una herramienta cliente local para iOS, iPadOS y macOS. No vende ni opera servidores VPN ni ofrece SLA sobre servidores configurados por el usuario."
      },
      {
        "h": "2. Cero Recopilación de Datos",
        "p": "SuperRay se ejecuta localmente en su dispositivo sin registro de cuentas y nunca recopila, almacena ni comercializa su tráfico, consultas DNS, direcciones IP o credenciales."
      },
      {
        "h": "3. Sincronización iCloud Cifrada y Recomendación de Región IP",
        "p": "La sincronización opcional con iCloud cifra sus datos localmente con AES-256-GCM en su cuenta privada de Apple. La detección opcional de país IP consulta endpoints públicos directamente desde su dispositivo."
      },
      {
        "h": "4. Verificación de Licencia en App Store",
        "p": "Valida la compra única (hasta 10 dispositivos personales) mediante transacciones criptográficas StoreKit 2 y un hash de hardware anónimo e irreversible."
      },
      {
        "h": "5. Responsabilidad del Usuario",
        "p": "El pago único en App Store corresponde exclusivamente a la herramienta técnica. El usuario debe utilizar el software respetando las leyes aplicables."
      }
    ]
  },
  "dl": {
    "title": "Descarga y Licencia",
    "subtitle": "Obtenga SuperRay en el Apple App Store oficial. Una sola compra desbloquea iPhone, iPad y Mac bajo su Apple ID (hasta 10 dispositivos), sin suscripciones ni registro de cuentas.",
    "storeBtn": "Descargar en el App Store",
    "platforms": [
      {
        "icon": "iphone",
        "name": "iPhone y iPhone Duo",
        "req": "iOS 17.0+ · Optimizado para iOS 27",
        "desc": "Los 19 protocolos, enrutamiento IP multipaís, conexión en 1 toque desde Centro de Control, importación QR por cámara y automatización Wi-Fi / Móvil."
      },
      {
        "icon": "ipad",
        "name": "iPad",
        "req": "iPadOS 17.0+ · Optimizado para iPadOS 27",
        "desc": "Interfaz dividida adaptable en vertical y horizontal, soporte para Stage Manager y Split View, balanceadores y gestión de reglas."
      },
      {
        "icon": "mac",
        "name": "Mac",
        "req": "macOS 14.0+ · Apple Silicon",
        "desc": "VPN Global por Aplicación, monitor de velocidad y cuotas en la barra de menús, captura de paquetes, sandbox de rutas, test DNS y lector QR en pantalla."
      }
    ],
    "rules": [
      {
        "title": "Pago Único, Cero Suscripciones",
        "desc": "El importe en el App Store corresponde únicamente a la herramienta cliente. Sin cobros mensuales ni anuales, ni venta interna de servidores."
      },
      {
        "title": "1 Apple ID · Hasta 10 Dispositivos Personales",
        "desc": "Una única compra autoriza simultáneamente hasta 10 dispositivos Apple personales (iPhone, iPhone Duo, iPad y Mac) con su mismo Apple ID."
      },
      {
        "title": "Verificación Silenciosa con StoreKit 2",
        "desc": "La licencia se valida silenciosamente en segundo plano mediante transacciones criptográficas StoreKit 2 de Apple, sin ventanas molestas."
      },
      {
        "title": "Restauración Fácil y Control de Actualizaciones",
        "desc": "Al cambiar de equipo basta pulsar Restaurar Compra. Las alertas de nueva versión permiten Actualizar, Omitir Versión o No Recordar, con actualización independiente de GeoIP."
      }
    ],
    "stepsHeading": "Comience en 3 Pasos",
    "steps": [
      {
        "title": "Instale desde el Apple App Store",
        "desc": "Descargue SuperRay en su iPhone, iPad o Mac con su Apple ID de compra."
      },
      {
        "title": "Activación Automática y Sincronización iCloud Opcional",
        "desc": "StoreKit 2 activa su licencia al instante. Active iCloud cifrado con AES-256-GCM si desea sincronizar ajustes entre sus equipos."
      },
      {
        "title": "Importe Su Suscripción o Nodo y Conecte",
        "desc": "Pegue un enlace de suscripción (Base64, Clash YAML, sing-box JSON, .ovpn, .conf), escanee un QR o cree su servidor manualmente, elija los países de enrutamiento IP y conecte localmente."
      }
    ]
  }
};
