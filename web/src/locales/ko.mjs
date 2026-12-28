export default {
  "seo": {
    "title": "SuperRay 공식 웹사이트 — iPhone · iPad · Mac 네이티브 프로토콜 연결 및 IP 스플릿 라우팅 클라이언트 도구",
    "description": "SuperRay는 iPhone, iPhone Duo, iPad 및 macOS용으로 설계된 iOS 27 / macOS 27 Liquid Glass 네이티브 네트워크 프로토콜 시각화 및 IP 분할 라우팅 클라이언트 도구입니다. 19가지 프로토콜, 통합 구독 자동 설정(Base64, Clash YAML, sing-box JSON, .ovpn, .conf), macOS 앱별 글로벌 VPN, 4모드 로드 밸런서, Clash / Xray 규칙 가져오기를 지원하며 100% 로컬에서 실행됩니다.",
    "keywords": "SuperRay, Apple 네트워크 클라이언트, 프로토콜 라우팅 도구, macOS 앱별 VPN, IP 분할 라우팅, VLESS, WireGuard, Hysteria2, IKEv2, OpenVPN, Tor, Clash 규칙, Xray, Liquid Glass",
    "orgDescription": "Dcom Group Limited는 Apple 플랫폼용 네이티브 프로토콜 시각화 및 라우팅 클라이언트 도구인 SuperRay의 기술 제공사(소프트웨어 개발사)입니다.",
    "featureList": [
      "순수 로컬 프로토콜 시각화 및 라우팅 클라이언트 도구 (노드 및 중계 회선 미제공, 사용자 직접 구성)",
      "iOS 27 및 macOS 27 Liquid Glass 네이티브 인터페이스 (iPhone, iPhone Duo, iPad, Mac 완벽 대응)",
      "VLESS, VMess, Trojan, Shadowsocks, Hysteria2, MASQUE, TUIC v5, WireGuard, IKEv2, IPsec, OpenVPN, SSH, Tor 등 19종 프로토콜 지원",
      "통합 구독 및 설정 원스텝 자동 구성 (URI / Base64, Clash & Mihomo YAML, sing-box JSON, OpenVPN .ovpn, WireGuard .conf, .superray) 및 트래픽 할당량·만료일 자동 동기화",
      "macOS 지정 앱별 글로벌 VPN (선택한 앱과 하위 프로세스만 터널로 라우팅)",
      "다국가 IP 스플릿 라우팅 (현재 IP 국가 자동 추천 및 Xray JSON / Clash YAML / .list 규칙 가져오기)",
      "4전략 플랫 로드 밸런서 (라운드 로빈, Google 204 최소 지연, 최소 부하, 동시 요청 대역폭 집약)",
      "AES-256-GCM 영지식 iCloud 동기화, Face ID / Touch ID 잠금, 사용자 데이터 수집 및 저장 제로",
      "App Store 일회성 구매 라이선스 (1회 구매로 최대 10대 개인 기기 활성화)"
    ]
  },
  "nav": {
    "architecture": "프로토콜",
    "features": "핵심 기능",
    "protocols": "19종 프로토콜",
    "macosPro": "macOS",
    "faq": "FAQ",
    "toggleTheme": "라이트 / 다크 모드 전환"
  },
  "pages": {
    "navHome": "홈",
    "navRouting": "IP 라우팅",
    "navPrivacy": "개인정보·오픈소스",
    "navDownload": "다운로드",
    "devicesStatLabel": "개인 기기 지원",
    "zeroLogsStatLabel": "트래픽 로그 저장",
    "transparencyCardTitle": "개인정보, 시스템 권한 및 오픈소스 공개",
    "transparencyCardBody": "100% 로컬 실행, 계정 가입 불필요. 모든 Apple 시스템 권한 용도와 통합된 오픈소스 엔진 라이선스를 투명하게 공개합니다.",
    "routePreviewHeading": "실시간 라우팅 판정",
    "macToolCaptureDesc": "HTTP/HTTPS 연결 메타데이터와 지연 시간을 로컬에서 분석합니다.",
    "macToolSandboxDesc": "도메인, CIDR 또는 앱이 어떤 라우팅 규칙에 매칭되는지 즉시 검증합니다.",
    "macToolDnsDesc": "DoH, DoT 및 UDP 응답을 나란히 비교하여 DNS 오염을 진단합니다.",
    "macToolQrTitle": "화면 QR 스캔",
    "macToolQrDesc": "카메라 없이 Mac 화면의 QR 코드를 즉시 인식합니다.",
    "permissionsHeading": "시스템 권한 투명성 안내",
    "permissionsSub": "SuperRay가 요청하는 모든 권한은 오직 기기 내 로컬 네트워크 기능을 위해서만 작동합니다.",
    "permissionsList": [
      {
        "name": "NetworkExtension (가상 NIC utun)",
        "scope": "핵심 터널",
        "desc": "기기 로컬에 가상 네트워크 인터페이스를 생성하여 설정된 프로토콜과 라우팅 규칙에 따라 패킷을 전달합니다."
      },
      {
        "name": "프로세스 소켓 라우팅 (macOS)",
        "scope": "macOS 선택",
        "desc": "Darwin libproc을 통해 선택한 앱 트래픽만 터널로 보내는 지정 앱 글로벌 VPN을 수행하며 페이로드는 검사하지 않습니다."
      },
      {
        "name": "카메라 및 Mac 화면 QR 스캔",
        "scope": "수동 실행 시",
        "desc": "QR 스캔 버튼을 눌렀을 때만 일회성으로 실행되며 백그라운드 작동이나 이미지 저장·전송은 없습니다."
      },
      {
        "name": "개인 iCloud 컨테이너",
        "scope": "선택적 E2EE",
        "desc": "동기화 활성화 시에만 기기에서 AES-256-GCM으로 암호화한 설정을 개인 Apple iCloud에 저장합니다."
      },
      {
        "name": "Face ID / Touch ID",
        "scope": "Secure Enclave",
        "desc": "Apple 보안 영역에서 로컬로 인증하여 노드 자격 증명과 QR 코드를 잠금 해제합니다."
      },
      {
        "name": "Wi-Fi SSID 감지",
        "scope": "자동 연결",
        "desc": "Wi-Fi별 자동 연결 규칙을 켠 경우에만 로컬에서 네트워크 이름을 대조합니다."
      }
    ],
    "uiConnected": "연결됨",
    "uiDisconnected": "연결 안 됨",
    "uiTapHint": "크리스탈 디스크를 클릭하여 로컬 터널 전환",
    "uiByRegion": "지역별 분기",
    "uiRegionSub": "대상 IP 국가별 자동 분할 라우팅",
    "uiGlobalProxy": "글로벌",
    "uiDirect": "직결",
    "uiDownlink": "다운로드",
    "uiUplink": "업로드",
    "uiLiveWaveform": "실시간 트래픽",
    "uiLanDirect": "로컬 LAN 통신",
    "uiAdBlock": "광고 및 추적 차단",
    "uiBypassSelected": "선택 지역 직결",
    "uiProxySelected": "선택 지역만 터널",
    "uiAutoIpRecommend": "현재 IP 국가 추천 (강제 선택 없음)",
    "uiClickFlagsHint": "왼쪽 국기를 클릭해 실시간 경로를 미리 확인하세요:",
    "exploreRoutingCta": "스마트 라우팅 보기",
    "exploreMacCta": "macOS Pro 보기",
    "uiControlCenterTitle": "제어 센터 빠른 토글",
    "uiControlCenterSub": "앱 실행 없이 원탭 즉시 연결",
    "uiTunnelVerdict": "터널 (utun)",
    "uiBlockedVerdict": "차단됨"
  },
  "hero": {
    "badge": "SuperRay v1.0.0",
    "platformsPill": "iPhone · iPad · Mac",
    "titleLead": "Apple 기기를 위한 ",
    "titleHighlight": "네이티브 연결 및 분할 라우팅 도구.",
    "lead": "iPhone, iPad, Mac에서 자체 노드를 깔끔하게 연결하고 분기하세요. 100% 로컬 실행, 로그 제로.",
    "toolNoticeTitle": "순수 클라이언트 도구: ",
    "toolNoticeBody": "SuperRay는 로컬 프로토콜 연결 및 라우팅 관리만 제공하며 어떠한 노드나 트래픽 중계 서비스도 판매·제공하지 않습니다.",
    "primaryCta": "App Store에서 다운로드",
    "secondaryCta": "작동 원리",
    "trust1": "자체 노드 사용",
    "trust2": "로컬 실행 · 무로그",
    "trust3": "최대 10대 기기"
  },
  "stage": {
    "interactiveHint": "글래스 오브를 클릭해 연결 애니메이션을 체험하세요",
    "connectedStatus": "터널 활성화 · 측정 완료 38 ms",
    "idleStatus": "대기 중 · 오브를 클릭해 연결",
    "tabConnect": "연결",
    "tabNodes": "노드",
    "tabRouting": "라우팅",
    "tabToolbox": "도구함",
    "tabSettings": "설정",
    "menuBarTitle": "메뉴 막대 모니터",
    "quotaSample": "데이터 풀: 128.4 GB / 500 GB",
    "endpointLabel": "사용자 구성 노드",
    "perAppLabel": "macOS 지정 앱 글로벌 VPN",
    "toolCapture": "패킷 캡처",
    "toolSandbox": "라우트 샌드박스",
    "toolDns": "DNS 오염 검사",
    "toolBalancer": "로드 밸런서",
    "iconStripLabel": "기본 내장 iOS 27 & macOS 27 아이콘:",
    "iconAutoLight": "자동 / 라이트",
    "iconDark": "다크",
    "iconBlue": "스타 블루"
  },
  "arch": {
    "eyebrow": "투명한 로컬 도구 아키텍처",
    "title": "중계 없는 순수 로컬 클라이언트 도구",
    "subtitle": "SuperRay는 현대적인 네트워크 프로토콜을 위한 터미널 또는 브라우저와 같습니다. 프로토콜 컴파일, 암호화, 라우팅 결정이 모두 사용자의 Apple 기기 내부에서 직접 수행됩니다.",
    "step1Title": "SuperRay 클라이언트 (사용자 기기)",
    "step1Body": "프로토콜 파라미터 시각화 컴파일, Apple NetworkExtension(utun) 및 시스템 프록시 관리, 오프라인 GeoIP 매칭 및 macOS 앱별 소켓 라우팅을 로컬에서 처리합니다.",
    "step2Title": "사용자 자체 서버 또는 게이트웨이",
    "step2Body": "암호화된 패킷은 사용자의 기기에서 직접 구축한 VPS, 기업 게이트웨이 또는 서드파티 노드로 곧바로 전송됩니다.",
    "step3Title": "목적지 네트워크 및 서비스",
    "step3Body": "선택한 국가/지역이나 지정된 앱만 터널을 통과하며, 나머지 일반 트래픽은 최고 속도로 직접 연결됩니다.",
    "zeroTitle": "중계 제로 · 회원가입 불필요 · 로그 수집 제로:",
    "zeroBody": "기술 제공사 Dcom Group Limited는 프록시 서버를 운영하지 않으며 어떠한 사용자 트래픽도 열람·저장·거래하지 않습니다.",
    "tableHeaders": [
      "비교 항목",
      "SuperRay (네이티브 클라이언트 도구)",
      "일반 상용 VPN 서비스"
    ],
    "tableRows": [
      [
        "핵심 역할",
        "로컬 프로토콜 시각화, 연결 및 분할 라우팅 소프트웨어 도구",
        "서버 임대 및 트래픽 중계 구독 서비스"
      ],
      [
        "서버 / 노드 출처",
        "100% 사용자 직접 설정 (자체 서버, 사내 게이트웨이, 통합 구독 URL 및 URI/QR)",
        "공급업체가 운영하는 폐쇄형 서버 풀"
      ],
      [
        "지원 프로토콜",
        "19종 프로토콜 + 4모드 로드 밸런서 + 멀티홉 체인 통합 지원",
        "대부분 1~2개 자체 프로토콜로 제한"
      ],
      [
        "라우팅 및 앱 제어",
        "다국가 IP 분할, Xray/Clash 규칙 가져오기, macOS 앱별 VPN",
        "단순 전체 켜기/끄기 위주"
      ],
      [
        "개인정보 경로",
        "100% 로컬 실행, 개발사로 전송되는 트래픽·로그 제로",
        "모든 트래픽이 공급업체 서버를 경유"
      ],
      [
        "요금 모델",
        "App Store 일회성 구매 (최대 10대 개인 기기)",
        "매월 또는 매년 반복 구독 결제"
      ]
    ],
    "workflow": {
      "heading": "노드 생성부터 로드 밸런싱, 장애 진단까지 한눈에",
      "sub": "아래 단계를 클릭하여 복잡한 프로토콜 파라미터와 연결 원인 분석을 직관적인 네이티브 화면으로 확인해 보세요.",
      "cards": [
        {
          "key": "create",
          "title": "통합 구독 자동 설정 및 가이드형 수동 생성",
          "desc": "구독 URL(Base64, Clash / Mihomo YAML, sing-box JSON, .ovpn, .conf)만 붙여넣으면 노드 파싱과 트래픽 할당량 동기화를 자동 완료하며, 카메라/Mac 화면 QR 스캔과 19종 프로토콜의 기본·고급·JSON 수동 생성을 지원합니다.",
          "tags": "통합 구독 (Clash · sing-box · Base64) · QR · Basic / Advanced / JSON"
        },
        {
          "key": "nodes",
          "title": "4모드 플랫 로드 밸런서",
          "desc": "여러 직결 노드를 단일 계층 가상 노드로 묶어 라운드 로빈, Google 204 최소 지연, 최소 부하, 병렬 대역폭 집약 모드로 운용합니다.",
          "tags": "Round-Robin · 204 최소 지연 · 최소 부하 · 병렬 집약"
        },
        {
          "key": "diagnosis",
          "title": "4단계 연결 장애 정밀 진단",
          "desc": "실제 HTTP 204 지연 측정과 함께 연결 실패 시 로컬 네트워크 → DNS 해석 → 포트 도달성 → 프로토콜 핸드셰이크 순으로 원인을 분리합니다.",
          "tags": "로컬 네트워크 → DNS → 포트 → 핸드셰이크"
        }
      ]
    },
    "compareHeading": "순수 클라이언트 도구와 상용 VPN 서비스 비교"
  },
  "bento": {
    "eyebrow": "엔지니어링 깊이와 Apple 디자인",
    "title": "데스크톱급 정밀 제어와 직관적인 Apple 감성의 조화",
    "subtitle": "iOS 27 및 macOS 27 Liquid Glass 디자인을 적용하여 초보자용 파라미터 안내부터 전문가용 네트워크 진단 도구함까지 매끄럽게 통합했습니다.",
    "cards": [
      {
        "title": "macOS 지정 앱별 글로벌 VPN 및 엔지니어링 스위트",
        "body": "Mac에서 선택한 특정 앱(Terminal, Xcode, Cursor, 특정 브라우저 및 하위 보조 프로세스)만 글로벌 VPN을 통과시키고 나머지 앱은 직접 연결을 유지합니다. 통합 적응형 윈도우, 메뉴 막대 실시간 속도·트래픽 보드, HTTP/HTTPS 패킷 캡처, 라우트 샌드박스, DNS 오염 진단 및 화면 QR 코드 직접 스캔을 제공합니다.",
        "tags": [
          "지정 앱 글로벌 VPN",
          "utun / 시스템 프록시",
          "패킷 캡처",
          "메뉴 막대 모니터",
          "화면 QR 스캔"
        ]
      },
      {
        "title": "다국가 IP 스플릿 라우팅 및 서드파티 규칙 호환",
        "body": "현재 IP 국가를 자동 감지하여 스마트 추천(강제 기본 선택 없음, 연결 전 확인 지원)하며 240개 이상의 선명한 3:2 비율 국기를 제공합니다. Xray JSON, Clash YAML / Rule-Provider, Surge .list / .conf 및 superray://routing 링크 가져오기를 기본 지원합니다.",
        "tags": [
          "현재 IP 국가 추천",
          "Xray JSON",
          "Clash YAML",
          ".list 규칙 세트",
          "GeoIP DB 업데이트"
        ]
      },
      {
        "title": "4전략 프로페셔널 로드 밸런서",
        "body": "여러 직결 노드를 하나의 고가용성 가상 노드로 결합합니다(중첩 루프를 방지하는 단일 계층 구조). 라운드 로빈, Google generate_204 최소 지연, 실시간 최소 부하, 다중 노드 동시 요청 대역폭 집약 모드를 지원합니다.",
        "tags": [
          "라운드 로빈",
          "Google 204 최소 지연",
          "최소 부하 선택",
          "병렬 대역폭 집약"
        ]
      },
      {
        "title": "네트워크 환경 자동화 및 제어 센터 빠른 토글",
        "body": "Wi-Fi SSID별, 셀룰러 데이터, Mac 유선 이더넷별로 자동 연결 노드, 로드 밸런서 또는 직결 대기를 개별 지정할 수 있습니다. 노드가 구성된 상태에서는 iOS 제어 센터에서 앱을 열지 않고 즉시 켜고 끌 수 있습니다.",
        "tags": [
          "Wi-Fi SSID별 정책",
          "셀룰러 / 유선랜 연동",
          "제어 센터 즉시 연결",
          "Dynamic Island"
        ]
      },
      {
        "title": "영지식 E2EE iCloud 동기화 및 맞춤형 트래픽 풀",
        "body": "기기 내 AES-256-GCM 암호화를 통한 iCloud 동기화, Face ID / Touch ID 자격 증명 및 QR 잠금, 타 앱 오작동을 방지하는 superray:// 전용 공유 포맷, 단일 노드 및 다중 노드 공유 구독 주기별 데이터 사용량 추적을 제공합니다.",
        "tags": [
          "AES-256-GCM iCloud",
          "Face ID 잠금",
          "superray:// 전용 공유",
          "맞춤형 트래픽 풀"
        ]
      },
      {
        "title": "모든 Apple 기기 폼팩터 및 8개 국어 실시간 전환",
        "body": "iPhone 세로/가로 모드, iPhone Duo 폴더블 듀얼 화면, iPad 공간 분할 뷰, Apple Silicon Mac(유휴 CPU 점유율 0.5% 미만)에 완벽히 최적화되었으며 한국어, 영어, 중국어(간체/번체), 일본어, 러시아어, 스페인어, 프랑스어를 지원합니다.",
        "tags": [
          "iPhone & iPhone Duo",
          "iPad 공간 UI",
          "macOS 네이티브",
          "8개 언어 지원"
        ]
      }
    ]
  },
  "protocols": {
    "eyebrow": "범용 멀티 프로토콜 매트릭스",
    "title": "19종 프로토콜 및 로드 밸런서",
    "subtitle": "Base64, Clash / Mihomo YAML, sing-box JSON, .ovpn, WireGuard .conf 구독 URL을 원탭으로 자동 구성하고 데이터 사용량을 동기화하며, QR 스캔(카메라 / Mac 화면) 및 항목별 도움말이 포함된 수동 생성 폼을 지원합니다.",
    "groups": [
      {
        "title": "모던 TLS 및 스텔스 전송",
        "desc": "XTLS-Vision, REALITY, WebSocket, gRPC, HTTPUpgrade, XHTTP 완벽 시각 구성.",
        "items": [
          "VLESS (REALITY / Vision)",
          "VMess",
          "Trojan",
          "AnyTLS",
          "ShadowTLS v3"
        ]
      },
      {
        "title": "QUIC 및 초고속 UDP 프로토콜",
        "desc": "패킷 손실이 큰 구간에서도 빠른 처리량을 유지하는 HTTP/3 및 현대적 UDP 터널.",
        "items": [
          "Hysteria2",
          "MASQUE (HTTP/3)",
          "TUIC v5",
          "WireGuard"
        ]
      },
      {
        "title": "클래식 암호화 및 표준 프록시",
        "desc": "AEAD 및 SS-2022 암호 스위트와 개발자용 표준 원격 프록시 터널.",
        "items": [
          "Shadowsocks (AEAD / 2022)",
          "SSH 터널",
          "SOCKS5",
          "HTTP / HTTPS"
        ]
      },
      {
        "title": "엔터프라이즈 및 Apple 표준 VPN",
        "desc": "iPhone, iPad, Mac 전 플랫폼 기업 게이트웨이 및 표준 VPN 프로토콜 지원.",
        "items": [
          "IKEv2",
          "Cisco IPsec",
          "L2TP / IPsec",
          "OpenVPN (UDP / TCP)"
        ]
      },
      {
        "title": "어니언 익명 라우팅 및 고급 토폴로지",
        "desc": "3홉 Tor 어니언 라우팅(.onion) 및 멀티홉 릴레이 체인 구성.",
        "items": [
          "Tor 어니언 라우팅 (.onion)",
          "Multi-Hop 체인",
          "4모드 로드 밸런서"
        ]
      }
    ]
  },
  "licensing": {
    "eyebrow": "투명한 일회성 구매 라이선스",
    "title": "1회 구매, 최대 10대 기기 지원",
    "body": "SuperRay 구매 비용은 순수 클라이언트 소프트웨어 도구 기술 이용료이며, 숨겨진 정기 구독이나 계정 가입이 없습니다.",
    "bullets": [
      "동일 Apple ID로 iPhone, iPad, Mac 최대 10대 개인 기기 활성화 지원",
      "Apple StoreKit 2 암호화 서명 기반의 백그라운드 무음 정품 인증 확인",
      "새 버전 알림 시 지금 업데이트, 이번 버전 건너뛰기, 다시 알리지 않음 선택 가능",
      "검증된 내장 프로토콜 모듈로 충돌 방지 및 오프라인 GeoIP 데이터베이스 원클릭 업데이트 지원"
    ]
  },
  "specs": {
    "heading": "기술 사양 및 공식 정보",
    "appNameLabel": "앱 이름",
    "versionLabel": "현재 버전",
    "platformsLabel": "지원 플랫폼",
    "languagesLabel": "인터페이스 언어",
    "languagesValue": "8개 국어 (시스템 자동 매칭, 기본 영어)",
    "techProviderLabel": "기술 제공사",
    "supportLabel": "고객 피드백 이메일",
    "routingFormatsLabel": "호환 라우팅 규칙",
    "dataPolicyLabel": "개인정보 및 데이터 정책",
    "dataPolicyValue": "100% 로컬 실행 · 무로그 · 데이터 거래 제로",
    "subFormatsLabel": "지원 구독 및 설정 형식"
  },
  "oss": {
    "outerCaption": "하위 프로토콜 호환 구현에 검증된 오픈소스 프로젝트가 일부 포함됩니다.",
    "buttonLabel": "오픈소스 고지",
    "modalTitle": "오픈소스 구성 요소 및 감사 안내",
    "modalIntro": "SuperRay는 클라이언트 UI, 멀티 플랫폼 경험 및 시스템 NetworkExtension 계층을 독자 개발함과 동시에 하위 프로토콜 호환 구현에서 다음 오픈소스 프로젝트를 사용하며 감사를 표합니다:",
    "modalFooter": "모든 오픈소스 구성 요소는 SuperRay 각 버전과 함께 통합 안정성 검증을 거쳐 내장됩니다.",
    "items": {
      "xray": "VLESS, VMess, Trojan, Shadowsocks, Hysteria2, MASQUE, WireGuard 프로토콜 연결 및 라우팅 처리.",
      "quicgo": "자체 개발 TUIC v5 네이티브 확장 엔진을 위한 RFC 9000 QUIC 1.3, 0-RTT 핸드셰이크 및 BBR 혼잡 제어 전송 계층 제공.",
      "utls": "자체 개발 AnyTLS, ShadowTLS v3, SSH 터널 및 OpenVPN 네이티브 엔진을 위한 TLS 지문 모사 및 AEAD 암호화 프리미티브 제공.",
      "tor": "3홉 어니언 라우팅 익명 회로 및 .onion 네트워크 연결 지원.",
      "geodata": "전 세계 국가/지역 IP 대역(GeoIP) 및 도메인 분류(GeoSite) 오프라인 매칭 데이터."
    }
  },
  "faq": {
    "eyebrow": "자주 묻는 질문",
    "title": "다운로드 전 명확한 안내",
    "subtitle": "SuperRay의 순수 도구 포지셔닝, 지원 프로토콜, macOS 앱별 VPN 및 개인정보 보호 원칙에 대한 답변입니다.",
    "items": [
      {
        "q": "SuperRay가 VPN 서버나 노드를 제공하나요?",
        "a": "아니요, 절대 제공하지 않습니다. SuperRay는 네트워크 연결 및 프로토콜 분할 라우팅을 관리하는 순수 클라이언트 소프트웨어 도구입니다. 서버나 회선을 판매·중계하지 않으며, 사용자가 직접 구축하거나 확보한 서버를 설정하여 사용합니다."
      },
      {
        "q": "내 트래픽이나 개인 데이터를 수집하거나 저장하나요?",
        "a": "전혀 수집하지 않습니다. SuperRay는 구매 후 기기 로컬에서만 실행되며 계정 가입도 없습니다. 어떠한 사용자 데이터도 수집·저장·분석·매매하지 않으며, 선택적 iCloud 동기화는 기기 내에서 AES-256-GCM으로 암호화되어 개인 iCloud에만 저장됩니다."
      },
      {
        "q": "macOS 지정 앱 글로벌 VPN은 어떻게 작동하나요?",
        "a": "Mac에서 지정한 특정 애플리케이션(하위 프로세스 포함)만 암호화 터널을 통해 라우팅하고, 나머지 모든 앱은 기본 로컬 네트워크로 직접 연결되도록 분리합니다."
      },
      {
        "q": "Clash 또는 Xray 라우팅 규칙 파일을 가져올 수 있나요?",
        "a": "네. 다국가 IP 분할 라우팅 외에도 Xray Routing JSON, Clash YAML 규칙 및 rule-providers, Surge .list / .conf, superray://routing 빠른 링크 가져오기를 기본 지원합니다."
      },
      {
        "q": "구독 링크를 입력하면 노드가 자동으로 구성되나요?",
        "a": "네. Base64 혼합 링크, Clash / Mihomo YAML, sing-box JSON, OpenVPN (.ovpn), WireGuard (.conf), .superray 등 다양한 구독 URL이나 파일을 입력하면 SuperRay가 로컬에서 자동으로 노드를 파싱하고 프로필 이름(Profile-Title), 데이터 할당량 및 만료일(Subscription-Userinfo), 주기적 자동 갱신까지 한 번에 설정합니다."
      },
      {
        "q": "속도(지연 시간) 측정은 어떻게 이루어지나요?",
        "a": "실제 프로토콜 경로를 통한 Google generate_204 URL 테스트를 우선 수행하며 필요시 TCP 핸드셰이크 측정으로 자동 전환하여 실제 체감 속도와 일치하는 밀리초(ms)를 표시합니다."
      },
      {
        "q": "1회 구매로 몇 대의 기기에서 사용할 수 있나요?",
        "a": "App Store에서 1회 구매 시 동일한 Apple ID로 최대 10대의 개인 기기(iPhone, iPhone Duo, iPad, Mac)에서 사용할 수 있습니다."
      },
      {
        "q": "연결 실패 시 구체적인 원인을 알려주나요?",
        "a": "네. 서버 응답 없음, 포트 닫힘, TLS 핸드셰이크 오류, 인증 ID 불일치 등 구체적인 실패 원인을 진단해 명확히 안내합니다."
      },
      {
        "q": "기술 문의 및 피드백은 어디로 보내나요?",
        "a": "언제든지 공식 지원 이메일 service@superray.net으로 기술 제공사 Dcom Group Limited에 문의하실 수 있습니다."
      }
    ]
  },
  "compliance": {
    "title": "클라이언트 도구 포지셔닝 및 개인정보 안내",
    "body": "본 소프트웨어는 네트워크 연결 및 프로토콜 분할 라우팅 관리 기능만 제공하며 어떠한 노드, 회선 또는 데이터 중계 서비스도 제공하지 않습니다. 연결 서버 및 전송 경로는 사용자가 직접 구성하며 외부 회선이나 IP에 대한 SLA 보증을 제공하지 않습니다. 앱 구매 비용은 순수 도구 기술 이용료이며 로컬에서 작동하고 사용자 데이터를 절대 수집·저장·거래하지 않습니다. 사용자는 관련 법규를 준수해야 합니다."
  },
  "footer": {
    "tagline": "iPhone, iPad 및 Mac을 위한 네이티브 프로토콜 연결 및 정밀 스플릿 라우팅 클라이언트 도구.",
    "colProduct": "제품 기능",
    "colCompliance": "개인정보 및 고지",
    "colContact": "지원 및 공식 정보",
    "licensingLink": "라이선스 및 사양",
    "privacyLink": "개인정보 처리방침 및 이용약관",
    "shortNotice": "순수 로컬 프로토콜 연결 및 분할 라우팅 클라이언트 도구입니다. 노드나 중계 회선을 제공하지 않으며 어떠한 로그도 저장하지 않습니다."
  },
  "privacy": {
    "title": "개인정보 처리방침 및 클라이언트 이용약관",
    "metaDescription": "SuperRay 공식 개인정보 처리방침 및 이용약관 (기술 제공사: Dcom Group Limited). 100% 로컬 실행, 노드 미제공, 무로그 정책.",
    "updatedLabel": "시행일: 2026년 12월",
    "sections": [
      {
        "h": "1. 소프트웨어 포지셔닝 (순수 로컬 클라이언트 도구)",
        "p": "기술 제공사 Dcom Group Limited가 개발한 SuperRay는 iOS, iPadOS 및 macOS용 로컬 프로토콜 시각화 및 라우팅 클라이언트 도구입니다. VPN 서버나 중계 서비스를 제공하지 않으며 외부 회선에 대한 SLA를 보증하지 않습니다."
      },
      {
        "h": "2. 데이터 수집 제로 및 로컬 실행",
        "p": "SuperRay는 사용자 기기에서 로컬로 실행되며 접속 기록, DNS 요청, 대상 IP, 트래픽 내용 또는 노드 자격 증명을 절대 수집·저장·매매하지 않습니다."
      },
      {
        "h": "3. 종단간 암호화 iCloud 동기화 및 IP 국가 추천",
        "p": "선택적 iCloud 동기화는 기기에서 AES-256-GCM으로 암호화되어 개인 iCloud에만 저장됩니다. 로컬 IP 국가 추천 및 GeoIP 업데이트는 공개 엔드포인트에 직접 요청하며 개인 식별 정보를 당사로 전송하지 않습니다."
      },
      {
        "h": "4. App Store 정품 라이선스 확인",
        "p": "StoreKit 2 암호화 트랜잭션과 비가역적 익명 하드웨어 해시만을 사용하여 1회 구매당 최대 10대 기기 활성화를 무음 검증합니다."
      },
      {
        "h": "5. 사용자 법적 책임",
        "p": "App Store 결제 금액은 소프트웨어 도구 기술 비용입니다. 사용자는 현지 법률을 준수하여 본 도구를 사용해야 하며 자체 구성된 연결에 대한 모든 책임은 사용자에게 있습니다."
      }
    ]
  },
  "dl": {
    "title": "다운로드 및 라이선스 안내",
    "subtitle": "공식 Apple App Store에서 SuperRay를 다운로드하세요. 한 번의 일회성 구매로 동일한 Apple ID의 iPhone, iPad, Mac(최대 10대)에서 구독료나 회원가입 없이 사용할 수 있습니다.",
    "storeBtn": "App Store에서 다운로드",
    "platforms": [
      {
        "icon": "iphone",
        "name": "iPhone & iPhone Duo",
        "req": "iOS 17.0+ · iOS 27 최적화",
        "desc": "19종 프로토콜, 다국가 IP 분할 라우팅, 제어 센터 원탭 즉시 연결, 카메라 QR 스캔 및 Wi-Fi/셀룰러 자동 연결 규칙 지원."
      },
      {
        "icon": "ipad",
        "name": "iPad",
        "req": "iPadOS 17.0+ · iPadOS 27 최적화",
        "desc": "세로·가로 적응형 분할 워크스페이스, 스테이지 매니저 및 Split View 지원, 로드 밸런서 및 규칙 세트 통합 관리."
      },
      {
        "icon": "mac",
        "name": "Mac",
        "req": "macOS 14.0+ · Apple Silicon 네이티브",
        "desc": "지정 앱별 글로벌 VPN, 메뉴 막대 실시간 속도·트래픽 모니터, 패킷 캡처, 라우트 샌드박스, DNS 검사 및 화면 QR 스캔 제공."
      }
    ],
    "rules": [
      {
        "title": "일회성 구매 · 반복 구독 없음",
        "desc": "App Store 결제 금액은 순수 클라이언트 도구 기술 요금이며 월간/연간 자동 결제나 서버 판매 업셀링이 전혀 없습니다."
      },
      {
        "title": "동일 Apple ID 최대 10대 개인 기기 등록",
        "desc": "한 번 구매하면 동일한 Apple ID로 로그인된 개인 iPhone, iPhone Duo, iPad, Mac을 최대 10대까지 동시에 활성화할 수 있습니다."
      },
      {
        "title": "StoreKit 2 백그라운드 무음 검증",
        "desc": "Apple StoreKit 2 암호화 트랜잭션을 통해 백그라운드에서 조용히 정품 권한을 확인하므로 일상 사용 중 팝업 방해가 없습니다."
      },
      {
        "title": "손쉬운 구매 복원 및 업데이트 선택권",
        "desc": "기기 변경 시 구매 복원으로 즉시 활성화할 수 있으며, 버전 업데이트 시 지금 업데이트·이번 버전 건너뛰기·다시 알리지 않음을 직접 선택할 수 있습니다."
      }
    ],
    "stepsHeading": "3단계 빠른 시작 가이드",
    "steps": [
      {
        "title": "Apple App Store에서 설치",
        "desc": "구매한 Apple ID로 iPhone, iPad 또는 Mac에 SuperRay를 설치합니다."
      },
      {
        "title": "자동 정품 인증 및 선택적 iCloud 동기화",
        "desc": "실행 즉시 StoreKit 2가 기기 좌석을 활성화하며, 필요 시 AES-256-GCM 종단간 암호화 iCloud 동기화를 켤 수 있습니다."
      },
      {
        "title": "구독 또는 자체 노드 추가 후 연결",
        "desc": "구독 URL(Base64, Clash YAML, sing-box JSON, .ovpn, .conf) 붙여넣기, QR 스캔 또는 수동 입력으로 노드를 구성하고 분기 국가를 선택해 연결합니다."
      }
    ]
  }
};
