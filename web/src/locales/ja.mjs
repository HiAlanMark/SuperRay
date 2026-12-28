export default {
  "seo": {
    "title": "SuperRay 公式サイト — iPhone・iPad・Mac 向けネイティブプロトコル接続＆IPスプリットルーティングツール",
    "description": "SuperRay は iPhone、iPhone Duo、iPad、macOS 向けに設計された iOS 27 / macOS 27 Liquid Glass ネイティブのネットワークプロトコル可視化・IP分流クライアントツールです。19種類のプロトコル、全形式サブスクリプション自動設定（Base64、Clash YAML、sing-box JSON、.ovpn、.conf）、macOS アプリ別グローバルVPN、4モード負荷分散、Clash / Xray ルール取込に対応。100%ローカル動作・ゼロログ。",
    "keywords": "SuperRay, Apple ネットワーククライアント, プロトコル分流ツール, macOS アプリ別VPN, IPスプリットルーティング, VLESS, WireGuard, Hysteria2, IKEv2, OpenVPN, Tor, Clash ルール, Xray, Liquid Glass",
    "orgDescription": "Dcom Group Limited は、Apple プラットフォーム向けネイティブプロトコル可視化・ルーティングツール SuperRay の技術提供元（ソフトウェア開発元）です。",
    "featureList": [
      "純粋なローカルプロトコル可視化・ルーティング管理クライアントツール（サーバー・回線の販売や中継は一切なし）",
      "iOS 27 / macOS 27 Liquid Glass ネイティブ設計（iPhone・iPhone Duo・iPad・Mac 対応）",
      "VLESS、VMess、Trojan、Shadowsocks、Hysteria2、MASQUE、TUIC v5、WireGuard、IKEv2、IPsec、OpenVPN、SSH、Tor など19プロトコル対応",
      "全形式サブスクリプション＆設定のワンステップ自動構成（URI / Base64、Clash & Mihomo YAML、sing-box JSON、OpenVPN .ovpn、WireGuard .conf、.superray）と通信量・有効期限の自動同期",
      "macOS 指定アプリ別グローバルVPN（選択したアプリと子プロセスのみをトンネル経由に制御）",
      "複数国IPスプリットルーティング（現在地IP自動推薦、Xray JSON / Clash YAML / .list ルールインポート対応）",
      "4戦略フラット負荷分散（ラウンドロビン、Google 204 最小遅延、最小負荷、同時リクエスト帯域集約）",
      "AES-256-GCM ゼロ知識 iCloud 同期、Face ID / Touch ID ロック、ユーザーデータの収集・保存ゼロ",
      "App Store 買い切りライセンス（1回の購入で最大10台の個人デバイスに対応）"
    ]
  },
  "nav": {
    "architecture": "プロトコル",
    "features": "主な機能",
    "protocols": "19プロトコル",
    "macosPro": "macOS",
    "faq": "FAQ",
    "toggleTheme": "ライト／ダーク外観を切り替え"
  },
  "pages": {
    "navHome": "ホーム",
    "navRouting": "IP分流",
    "navPrivacy": "プライバシー・OSS",
    "navDownload": "ダウンロード",
    "devicesStatLabel": "個人デバイス対応",
    "zeroLogsStatLabel": "通信ログ保存",
    "transparencyCardTitle": "プライバシー・権限・オープンソース公開",
    "transparencyCardBody": "100%ローカル動作、アカウント不要。すべてのシステム権限の用途と統合オープンソースコンポーネントを透明に公開しています。",
    "routePreviewHeading": "リアルタイム経路判定",
    "macToolCaptureDesc": "HTTP/HTTPS 接続メタデータとレイテンシをローカルで確認。",
    "macToolSandboxDesc": "任意のドメイン・IP・アプリがどの分流ルールに一致するか即座に検証。",
    "macToolDnsDesc": "DoH・DoT・UDP リゾルバの応答を並べて比較しDNS汚染を特定。",
    "macToolQrTitle": "画面QRスキャン",
    "macToolQrDesc": "カメラを開かず Mac 画面上のQRコードを直接読み取り。",
    "permissionsHeading": "システム権限の透明性一覧",
    "permissionsSub": "SuperRay が要求する権限はすべて端末内での明確なネットワーク機能にのみ使用されます。",
    "permissionsList": [
      {
        "name": "NetworkExtension (仮想NIC utun)",
        "scope": "コアトンネル",
        "desc": "端末内にローカル仮想ネットワークインターフェースを作成し、設定されたプロトコルと分流ルールに従ってパケットを転送します。"
      },
      {
        "name": "プロセス別ソケット識別 (macOS)",
        "scope": "macOS 任意",
        "desc": "Darwin libproc により対象アプリの通信のみを VPN 経由にする「指定アプリ別VPN」を実現します。通信内容は検査しません。"
      },
      {
        "name": "カメラ・Mac画面QR読み取り",
        "scope": "手動実行時のみ",
        "desc": "「QRコードをスキャン」を押した瞬間のみ単発起動します。バックグラウンド動作や画像の保存・送信は一切ありません。"
      },
      {
        "name": "個人 iCloud コンテナ",
        "scope": "任意 E2EE 同期",
        "desc": "同期を有効にした場合のみ、端末内で AES-256-GCM 暗号化した設定をご自身の Apple iCloud に保存します。"
      },
      {
        "name": "Face ID / Touch ID",
        "scope": "Secure Enclave",
        "desc": "Apple 標準認証によりマスクされた認証情報とQRを保護します。生体情報はアプリに渡されません。"
      },
      {
        "name": "Wi-Fi SSID 取得",
        "scope": "自動切替",
        "desc": "Wi-Fi ごとの自動接続ルールを有効にした場合のみローカルでネットワーク名を照合します。"
      }
    ],
    "uiConnected": "接続済み",
    "uiDisconnected": "未接続",
    "uiTapHint": "クリスタルディスクをクリックして接続切替",
    "uiByRegion": "地域別分流",
    "uiRegionSub": "宛先IPの国・地域ごとに自動分流",
    "uiGlobalProxy": "グローバル",
    "uiDirect": "ダイレクト",
    "uiDownlink": "ダウンロード",
    "uiUplink": "アップロード",
    "uiLiveWaveform": "リアルタイム通信波形",
    "uiLanDirect": "ローカルLAN機器間通信",
    "uiAdBlock": "広告・トラッカー遮断",
    "uiBypassSelected": "選択地域を直結",
    "uiProxySelected": "選択地域のみ経由",
    "uiAutoIpRecommend": "現在地IPの国を自動推薦（強制選択なし）",
    "uiClickFlagsHint": "左側の国旗をクリックして経路判定をプレビュー：",
    "exploreRoutingCta": "IP分流の詳細を見る",
    "exploreMacCta": "macOS Pro を見る",
    "uiControlCenterTitle": "コントロールセンター",
    "uiControlCenterSub": "アプリを開かずワンタップ接続",
    "uiTunnelVerdict": "トンネル (utun)",
    "uiBlockedVerdict": "遮断済み"
  },
  "hero": {
    "badge": "SuperRay v1.0.0",
    "platformsPill": "iPhone · iPad · Mac",
    "titleLead": "Apple 端末のための、",
    "titleHighlight": "ネイティブ接続＆分流ツール。",
    "lead": "iPhone・iPad・Mac で独自ノードをシンプルに接続・IP分流。100%ローカル動作、ログ保存ゼロ。",
    "toolNoticeTitle": "純粋なクライアントツール：",
    "toolNoticeBody": "SuperRay はローカル接続と分流管理のみを提供します。ノードやVPN回線の販売・通信中継は一切行いません。",
    "primaryCta": "App Store でダウンロード",
    "secondaryCta": "仕組みを見る",
    "trust1": "独自ノードを使用",
    "trust2": "ローカル動作 · ゼロログ",
    "trust3": "最大10台まで対応"
  },
  "stage": {
    "interactiveHint": "ガラスオーブをクリックして接続演出を体験",
    "connectedStatus": "接続中 · 計測完了 38 ms",
    "idleStatus": "待機中 · オーブをクリック",
    "tabConnect": "接続",
    "tabNodes": "ノード",
    "tabRouting": "ルーティング",
    "tabToolbox": "ツールボックス",
    "tabSettings": "設定",
    "menuBarTitle": "メニューバー常駐ボード",
    "quotaSample": "通信量プール：128.4 GB / 500 GB",
    "endpointLabel": "ユーザー設定ノード",
    "perAppLabel": "macOS 指定アプリ別グローバルVPN",
    "toolCapture": "パケット解析",
    "toolSandbox": "ルート検証",
    "toolDns": "DNS汚染診断",
    "toolBalancer": "負荷分散",
    "iconStripLabel": "標準搭載 iOS 27 & macOS 27 アイコン：",
    "iconAutoLight": "自動 / ライト",
    "iconDark": "ダーク",
    "iconBlue": "スターブルー"
  },
  "arch": {
    "eyebrow": "透明性の高いツール設計",
    "title": "中継ゼロの純粋なローカルツール",
    "subtitle": "SuperRay は現代のネットワークプロトコルを扱うための「SSHクライアント」や「ブラウザ」のような存在です。設定コンパイルも暗号化もルーティング判定もすべてお使いの Apple デバイス内で完結します。",
    "step1Title": "SuperRay クライアント（お使いの端末）",
    "step1Body": "プロトコル設定の可視化コンパイル、Apple NetworkExtension (utun) とシステムプロキシ制御、オフライン GeoIP 分流判定、macOS アプリ別ソケット制御をローカル実行します。",
    "step2Title": "ご自身のサーバー／ゲートウェイ",
    "step2Body": "暗号化された通信はお使いの端末から、自前構築VPS・社内ゲートウェイ・サードパーティ製ノードへ直接送信されます。",
    "step3Title": "目的のWebサービス・アプリ",
    "step3Body": "指定した国・地域や対象アプリのみをトンネル経由にし、その他の国内通信はそのまま高速にダイレクト接続します。",
    "zeroTitle": "中継ゼロ · アカウント登録不要 · ログ収集ゼロ：",
    "zeroBody": "技術提供元 Dcom Group Limited はプロキシサーバーを一切運用せず、ユーザーの通信データに触れたり保存・売買したりすることは決してありません。",
    "tableHeaders": [
      "比較項目",
      "SuperRay（ネイティブクライアントツール）",
      "一般的な商用VPNサービス"
    ],
    "tableRows": [
      [
        "役割",
        "ローカル動作のプロトコル可視化・接続・分流管理ソフトウェアツール",
        "サーバー貸出と通信中継を含む月額サービス"
      ],
      [
        "接続先サーバー",
        "100% ユーザー自身が構築・取得したノードやサブスクURL（Clash / sing-box / Base64 / QR）",
        "事業者が運用する固定サーバー群のみ"
      ],
      [
        "対応プロトコル",
        "19種類のプロトコル＋4戦略負荷分散＋多段チェーンを単一UIで統合",
        "通常 1〜2 種類の独自方式に限定"
      ],
      [
        "ルーティング精度",
        "複数国IP分流、Xray/Clash ルール取込、macOS アプリ別グローバルVPN",
        "端末全体の一括オン／オフが中心"
      ],
      [
        "プライバシー経路",
        "100% ローカル処理。開発元へ通信やログが送信されることは一切なし",
        "すべての通信が事業者のサーバーを通過"
      ],
      [
        "料金体系",
        "App Store 一回買い切り（最大10台の個人端末で利用可能）",
        "毎月または毎年の継続課金"
      ]
    ],
    "workflow": {
      "heading": "ノード作成から負荷分散、障害診断までを直感的に",
      "sub": "各ステップをクリックすると、複雑なプロトコル設定や原因切り分けをシンプルに可視化した実際の画面を確認できます。",
      "cards": [
        {
          "key": "create",
          "title": "全形式サブスク自動設定＆ガイド付き手動作成",
          "desc": "サブスクリプションURL（Base64、Clash / Mihomo YAML、sing-box JSON、.ovpn、.conf）を貼り付けるだけでノード解析と通信量同期を自動完了。カメラ／Mac画面QR読取や19プロトコルの基本・詳細・JSON手動作成にも対応します。",
          "tags": "自動サブスク (Clash · sing-box · Base64) · QR · Basic / Advanced / JSON"
        },
        {
          "key": "nodes",
          "title": "4モード・フラット負荷分散",
          "desc": "複数の直結ノードを単層の仮想高可用ノードに統合。ラウンドロビン、Google 204 最小遅延、最小負荷、並列帯域集約を選択可能です。",
          "tags": "Round-Robin · 204 最小遅延 · 最小負荷 · 帯域集約"
        },
        {
          "key": "diagnosis",
          "title": "4段階の接続トラブル精密診断",
          "desc": "HTTP 204 実測プローブに加え、接続失敗時は「ローカル通信 → DNS名前解決 → ポート到達性 → プロトコル認証」の4段階で原因を特定します。",
          "tags": "ローカル通信 → DNS → ポート → 認証ハンドシェイク"
        }
      ]
    },
    "compareHeading": "純クライアントツールと商用VPNサービスの違い"
  },
  "bento": {
    "eyebrow": "プロ仕様の深さと Apple の美意識",
    "title": "デスクトップ級の精密制御を、誰もが迷わない直感UIで",
    "subtitle": "iOS 27 / macOS 27 の Liquid Glass デザイン言語を採用。初心者向けの分かりやすいガイド付きフォームから、エンジニア向けの診断スイートまでシームレスに統合しています。",
    "cards": [
      {
        "title": "macOS 指定アプリ別グローバルVPN＆診断ツール群",
        "body": "Mac 上で特定のアプリ（Terminal、Xcode、Cursor、特定ブラウザ等とその子プロセス）だけをグローバルVPN経由にし、他のアプリは通常回線で直結可能。一体型アダプティブウィンドウ、メニューバー常駐のリアルタイム通信速度＆通信量ボード、HTTP/HTTPS パケットキャプチャ、ルート判定サンドボックス、DNS汚染比較、画面上のQRコード直接読み取りを搭載。",
        "tags": [
          "指定アプリ別VPN",
          "utun / システムプロキシ",
          "パケット解析",
          "メニューバー常駐",
          "画面QRスキャン"
        ]
      },
      {
        "title": "複数国IPスプリットルーティング＆外部ルール連携",
        "body": "現在のIPアドレスから国・地域を自動判別してスマート推薦（勝手に強制選択せず、接続時の確認ダイアログにも対応）。240以上の高精細3:2比率国旗を備え、Xray JSON、Clash YAML / Rule-Provider、Surge .list / .conf、superray://routing リンクのワンタップ取込に対応します。",
        "tags": [
          "現在地IP自動推薦",
          "Xray JSON",
          "Clash YAML",
          ".list ルール集",
          "GeoIP DB更新"
        ]
      },
      {
        "title": "4戦略プロフェッショナル負荷分散",
        "body": "複数の直結ノードを束ねて仮想ノードを作成（循環参照を防ぐ単層フラット設計）。ラウンドロビン、Google generate_204 実測遅延優先、最小負荷優先、さらに複数ノードへ同時リクエストして帯域を引き上げる並列集約モードを備えています。",
        "tags": [
          "ラウンドロビン",
          "Google 204 低遅延優先",
          "負荷ベース選択",
          "並列帯域集約"
        ]
      },
      {
        "title": "ネットワーク環境オートメーション＆コントロールセンター",
        "body": "Wi-Fi の SSID ごと、モバイル通信、Mac の有線LANごとに自動接続ノード・負荷分散・ダイレクト待機を個別設定。有効なノードが設定されていれば、iOS コントロールセンターからアプリを開かずにワンタップで即時接続できます。",
        "tags": [
          "SSID別自動接続",
          "モバイル / 有線LAN連動",
          "コントロールセンター即時切替",
          "Dynamic Island"
        ]
      },
      {
        "title": "ゼロ知識 E2EE iCloud 同期＆カスタム通信量プール",
        "body": "端末側 AES-256-GCM 暗号化による iCloud 同期、Face ID / Touch ID による認証情報・QR保護、他アプリへの誤遷移を防ぐ superray:// 共有フォーマット、単一ノードまたは複数ノード合算の月次データ通信量管理を完備。",
        "tags": [
          "AES-256-GCM iCloud",
          "Face ID 保護",
          "superray:// 安全共有",
          "月次通信量プール"
        ]
      },
      {
        "title": "Apple 全フォームファクタ＆8言語リアルタイム切替",
        "body": "iPhone（縦向き・横向き）、iPhone Duo 折りたたみ2画面、iPad 空間スプリット表示、Apple Silicon Mac（アイドル時CPU負荷 0.5% 未満）に完全最適化。日本語・英語・中国語（簡体/繁体）・韓国語・ロシア語・スペイン語・フランス語に対応。",
        "tags": [
          "iPhone & iPhone Duo",
          "iPad 最適化",
          "macOS ネイティブ",
          "8言語対応"
        ]
      }
    ]
  },
  "protocols": {
    "eyebrow": "マルチプロトコル互換マトリクス",
    "title": "19種類のプロトコル＆負荷分散",
    "subtitle": "Base64、Clash / Mihomo YAML、sing-box JSON、.ovpn、WireGuard .conf 等のサブスクリプションURLからワンタップで自動設定・通信量同期が可能。カメラ／Mac画面QR読取や解説付き手動作成フォームも完備しています。",
    "groups": [
      {
        "title": "モダン TLS・高耐性トランスポート",
        "desc": "XTLS-Vision、REALITY、WebSocket、gRPC、HTTPUpgrade、XHTTP を視覚的に構成。",
        "items": [
          "VLESS (REALITY / Vision)",
          "VMess",
          "Trojan",
          "AnyTLS",
          "ShadowTLS v3"
        ]
      },
      {
        "title": "QUIC・高速UDPプロトコル",
        "desc": "高パケットロス環境や長距離回線に強い HTTP/3 および高速UDPトンネル。",
        "items": [
          "Hysteria2",
          "MASQUE (HTTP/3)",
          "TUIC v5",
          "WireGuard"
        ]
      },
      {
        "title": "定番暗号スイート＆標準プロキシ",
        "desc": "AEAD / SS-2022 暗号スイートと開発現場で標準的なプロキシトンネル。",
        "items": [
          "Shadowsocks (AEAD / 2022)",
          "SSH トンネル",
          "SOCKS5",
          "HTTP / HTTPS"
        ]
      },
      {
        "title": "エンタープライズ＆Apple 標準VPN",
        "desc": "iPhone・iPad・Mac すべてで企業ゲートウェイや標準VPN規格に対応。",
        "items": [
          "IKEv2",
          "Cisco IPsec",
          "L2TP / IPsec",
          "OpenVPN (UDP / TCP)"
        ]
      },
      {
        "title": "オニオン匿名通信＆高度なトポロジー",
        "desc": "3ホップ Tor オニオンルーティングおよび多段中継チェーン構成。",
        "items": [
          "Tor オニオンルーティング (.onion)",
          "Multi-Hop 多段チェーン",
          "4モード負荷分散"
        ]
      }
    ]
  },
  "licensing": {
    "eyebrow": "明快な買い切りライセンス",
    "title": "一度の購入で、最大10台の端末に",
    "body": "SuperRay の価格はクライアントツールに対する買い切りの技術利用料です。月額課金や回線販売、アカウント作成は一切ありません。",
    "bullets": [
      "同一 Apple ID の iPhone・iPad・Mac で最大10台のハードウェアまで有効化",
      "Apple StoreKit 2 によるバックグラウンド定期サイレント認証で操作を妨げません",
      "新バージョン通知は「今すぐ更新」「このバージョンをスキップ」「今後表示しない」から選択可能",
      "安定性検証済みの内蔵プロトコルモジュール＋いつでも更新可能なオフライン GeoIP データベース"
    ]
  },
  "specs": {
    "heading": "技術仕様・公式情報",
    "appNameLabel": "アプリ名",
    "versionLabel": "最新バージョン",
    "platformsLabel": "対応プラットフォーム",
    "languagesLabel": "対応言語",
    "languagesValue": "8言語（OS言語自動一致・既定は英語）",
    "techProviderLabel": "技術提供元",
    "supportLabel": "サポート窓口",
    "routingFormatsLabel": "対応ルール形式",
    "dataPolicyLabel": "データ・プライバシー方針",
    "dataPolicyValue": "100% ローカル動作 · ログ保存ゼロ · データ取引ゼロ",
    "subFormatsLabel": "対応サブスク・設定形式"
  },
  "oss": {
    "outerCaption": "下位プロトコル互換実装において一部オープンソースコンポーネントを使用しています。",
    "buttonLabel": "オープンソース表記",
    "modalTitle": "オープンソースコンポーネントに関する謝辞",
    "modalIntro": "SuperRay はクライアントUI、マルチデバイス体験、およびシステム NetworkExtension 層を独自開発しつつ、下位プロトコル互換実装において以下の優れたオープンソースプロジェクトを使用し、感謝を表します：",
    "modalFooter": "各コンポーネントは SuperRay 本体リリースごとに統合テスト・安定性検証を経たローカルモジュールとして同梱されています。",
    "items": {
      "xray": "VLESS、VMess、Trojan、Shadowsocks、Hysteria2、MASQUE、WireGuard 等の接続およびルーティング処理。",
      "quicgo": "独自開発の TUIC v5 ネイティブ拡張エンジン向けに RFC 9000 QUIC 1.3、0-RTT ハンドシェイクおよび BBR 輻輳制御トランスポートを提供。",
      "utls": "独自開発の AnyTLS、ShadowTLS v3、SSH トンネルおよび OpenVPN ネイティブエンジン向けに TLS フィンガープリント擬態と AEAD 暗号プリミティブを提供。",
      "tor": "3ホップ・オニオンルーティング匿名回線および .onion 接続サポート。",
      "geodata": "世界各国の IP アドレス範囲 (GeoIP) およびドメイン分類 (GeoSite) オフライン判定データ。"
    }
  },
  "faq": {
    "eyebrow": "よくある質問 (FAQ)",
    "title": "導入前の疑問に明確にお答えします",
    "subtitle": "SuperRay のツールとしての位置付け、対応プロトコル、macOS アプリ別VPN、プライバシー保護について。",
    "items": [
      {
        "q": "SuperRay は VPN サーバーやノードを提供していますか？",
        "a": "いいえ、一切提供していません。SuperRay はネットワーク接続およびプロトコル分流を管理する純粋なクライアントツールです。サーバーや通信回線の販売・中継は行っておらず、ご自身で構築または取得された接続先を設定してご利用いただきます。"
      },
      {
        "q": "通信履歴や個人データが収集・保存されることはありますか？",
        "a": "一切ありません。SuperRay は買い切り後すべてお使いの端末内でローカル動作し、アカウント登録も不要です。通信データや設定情報の収集・保存・解析・売買は決していたしません。iCloud 同期を有効にした場合も端末内で AES-256-GCM 暗号化された上で個人の iCloud に保存されます。"
      },
      {
        "q": "macOS の「指定アプリ別グローバルVPN」とは何ですか？",
        "a": "Mac 上で選択した特定のアプリケーション（開発ツールや特定のブラウザ等、その子プロセスを含む）の通信のみをトンネル経由にし、他のすべてのアプリは通常回線のままダイレクト通信させる機能です。"
      },
      {
        "q": "Clash や Xray のルーティングルールをインポートできますか？",
        "a": "はい。複数国IPスプリットルーティングに加え、Xray Routing JSON、Clash YAML（rules / rule-providers）、Surge .list / .conf、および superray://routing クイックリンクのインポートに標準対応しています。"
      },
      {
        "q": "サブスクリプションURLを入力するだけで自動的に設定されますか？",
        "a": "はい。Base64 混合リンク、Clash / Mihomo YAML、sing-box JSON、OpenVPN (.ovpn)、WireGuard (.conf)、.superray などあらゆる形式のサブスクURLや設定ファイルを貼り付けるだけで、対応ノードの抽出、プロファイル名（Profile-Title）、データ残量・有効期限（Subscription-Userinfo）、定期自動更新まで端末内で自動構成されます。"
      },
      {
        "q": "速度テスト（レイテンシ計測）はどのような方式ですか？",
        "a": "実際のプロトコル経路を通じた Google generate_204 URL テストを優先し、非対応環境では TCP ハンドシェイク計測へ自動フォールバックするため、実体感に即した正確なミリ秒を表示します。"
      },
      {
        "q": "1回の購入で何台の Apple デバイスに使えますか？",
        "a": "App Store での1回の購入により、同じ Apple ID で最大10台の個人デバイス（iPhone、iPhone Duo、iPad、Mac）でご利用いただけます。"
      },
      {
        "q": "接続エラー時は原因が分かりますか？",
        "a": "はい。サーバー到達不可、ポート閉鎖、TLS ハンドシェイク失敗、UUID 等の認証不一致など、具体的な失敗箇所を分かりやすく診断・表示します。"
      },
      {
        "q": "サポートへの問い合わせ先は？",
        "a": "不具合報告やご質問は、技術提供元 Dcom Group Limited のサポートメール service@superray.net までお気軽にご連絡ください。"
      }
    ]
  },
  "compliance": {
    "title": "クライアントツールの位置付けとプライバシーに関するご案内",
    "body": "本ソフトウェアはネットワーク接続およびプロトコル分流管理機能のみを提供するクライアントツールであり、ノード、回線、データ中継サービスは一切提供いたしません。接続先サーバーおよび通信経路はユーザーご自身で設定・調達されるものであり、外部回線やIPの可用性保証（SLA）は行いません。アプリ代金はツール技術利用料であり、ソフトはローカルで動作し、ユーザーデータの収集・保存・売買・取引は一切行いません。法令を遵守してご利用ください。"
  },
  "footer": {
    "tagline": "iPhone・iPad・Mac のためのネイティブプロトコル接続＆高精度スプリットルーティングツール。",
    "colProduct": "製品機能",
    "colCompliance": "規約・プライバシー",
    "colContact": "サポート・公式情報",
    "licensingLink": "ライセンスと仕様",
    "privacyLink": "プライバシーポリシーと利用規約",
    "shortNotice": "100%ローカル動作のプロトコル接続・分流クライアントツール。サーバー提供や通信中継は一切行わず、ログも保存しません。"
  },
  "privacy": {
    "title": "プライバシーポリシーおよび利用規約",
    "metaDescription": "SuperRay 公式プライバシーポリシーおよびクライアントツール利用規約（技術提供元：Dcom Group Limited）。100% ローカル動作、ノード提供なし、ゼロログ。",
    "updatedLabel": "発効日：2026年12月",
    "sections": [
      {
        "h": "1. ソフトウェアの位置付け（純粋なローカルクライアントツール）",
        "p": "技術提供元 Dcom Group Limited が開発する SuperRay は、iOS・iPadOS・macOS 向けのプロトコル可視化およびルーティング管理クライアントツールです。VPNサーバーやノードの提供・中継サービスは一切行わず、外部回線に対するSLA保証もいたしません。"
      },
      {
        "h": "2. ゼロデータ収集とローカル実行",
        "p": "SuperRay はお使いの端末上でローカル実行されます。閲覧履歴、DNSクエリ、接続先IP、通信内容、インポートした認証情報を当社が収集・保存・解析・売買することは一切ありません。"
      },
      {
        "h": "3. iCloud E2EE 同期および現在地IP推薦",
        "p": "任意の iCloud 同期は端末上で AES-256-GCM により暗号化され、ユーザー個人の iCloud コンテナにのみ保存されます。現在地IPの国自動推薦や GeoIP 更新時は公開エンドポイントへ直接アクセスし、個人識別テレメトリは送信されません。"
      },
      {
        "h": "4. App Store ライセンス認証",
        "p": "StoreKit 2 の暗号署名トランザクションと不可逆な匿名ハードウェアハッシュのみを用いて、1購入あたり最大10台のデバイス認証を静かに検証します。"
      },
      {
        "h": "5. 法令遵守とユーザーの責任",
        "p": "App Store でのお支払いはツール技術料金です。各国の適用法令を遵守してご自身の責任において設定・ご利用ください。"
      }
    ]
  },
  "dl": {
    "title": "ダウンロードとライセンス",
    "subtitle": "公式 Apple App Store から配信。1回の買い切り購入で同じ Apple ID の iPhone・iPad・Mac（最大10台）で利用でき、月額課金やアカウント登録は不要です。",
    "storeBtn": "App Store で入手",
    "platforms": [
      {
        "icon": "iphone",
        "name": "iPhone & iPhone Duo",
        "req": "iOS 17.0+ · iOS 27 最適化",
        "desc": "全19プロトコル、複数国IP分流、コントロールセンターからの即時切替、カメラQR取込、Wi-Fi / モバイル通信連動に対応。"
      },
      {
        "icon": "ipad",
        "name": "iPad",
        "req": "iPadOS 17.0+ · iPadOS 27 最適化",
        "desc": "縦横アダプティブ2カラム設計、ステージマネージャ＆Split View 対応。大規模ルールセットや負荷分散ノードの管理に最適。"
      },
      {
        "icon": "mac",
        "name": "Mac",
        "req": "macOS 14.0+ · Apple Silicon ネイティブ",
        "desc": "指定アプリ別グローバルVPN、メニューバー速度＆通信量モニター、パケット解析、ルート検証、DNS診断、画面QRスキャンを搭載。"
      }
    ],
    "rules": [
      {
        "title": "1回買い切り・サブスク課金なし",
        "desc": "App Store での支払いはクライアントツールの技術利用料のみ。月額・年額の自動更新や回線販売のアップセルは一切ありません。"
      },
      {
        "title": "1つの Apple ID で最大10台まで認証",
        "desc": "ご購入の Apple ID でサインインした個人の iPhone、iPhone Duo、iPad、Mac を合計10台まで同時に有効化できます。"
      },
      {
        "title": "StoreKit 2 バックグラウンド静音認証",
        "desc": "Apple StoreKit 2 の暗号化トランザクションによりバックグラウンドで静かに正規ライセンスを確認し、日常作業を妨げません。"
      },
      {
        "title": "簡単な購入復元＆柔軟な更新通知",
        "desc": "機種変更時は「購入を復元」で即座に移行可能。アプリの更新通知は「今すぐ更新」「このバージョンをスキップ」「今後通知しない」から選べ、GeoIP は単独更新できます。"
      }
    ],
    "stepsHeading": "3ステップですぐに開始",
    "steps": [
      {
        "title": "App Store からインストール",
        "desc": "お使いの iPhone、iPad、または Mac に SuperRay をダウンロードします。"
      },
      {
        "title": "Apple ID で自動ライセンス有効化",
        "desc": "StoreKit 2 が自動的に正規シートを認証。必要に応じて AES-256-GCM 暗号化 iCloud 同期をオンにできます。"
      },
      {
        "title": "サブスクまたは独自ノードを追加して接続",
        "desc": "サブスクリプションURL（Base64、Clash YAML、sing-box JSON、.ovpn、.conf）の貼付、QRスキャン、または手動入力で接続先を設定し、IP分流地域を選んで接続します。"
      }
    ]
  }
};
