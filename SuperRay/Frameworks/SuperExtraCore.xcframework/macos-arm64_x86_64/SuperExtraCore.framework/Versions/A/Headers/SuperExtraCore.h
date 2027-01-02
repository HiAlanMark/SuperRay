#ifndef SUPER_EXTRA_CORE_H
#define SUPER_EXTRA_CORE_H

#ifdef __cplusplus
extern "C" {
#endif

typedef void (*SuperOpenVPNSettingsFn)(void *ctx, const char *settingsJSON);
typedef void (*SuperOpenVPNDisconnectFn)(void *ctx, const char *reason);

// 1. Extended Protocols Engine (TUIC v5, AnyTLS, ShadowTLS v3, SSH Tunnel)
char *SuperExtraCore_Version(void);
char *SuperExtraCore_TestConfig(const char *configJSON);
char *SuperExtraCore_StartInstance(const char *configJSON);
char *SuperExtraCore_StopInstance(int instanceID);
void SuperExtraCore_StopAll(void);
char *SuperExtraCore_PingOutbound(const char *outboundJSON, const char *testURL, int timeoutMs);
void SuperExtraCore_FreeString(char *ptr);

// 2. Native OpenVPN L3 Engine (UDP & TCP, AEAD & CBC, tls-auth & tls-crypt)
char *SuperOpenVPN_Version(void);
char *SuperOpenVPN_CompileProfile(const char *ovpnText, const char *profileName, const char *username, const char *password);
char *SuperOpenVPN_StartTunnel(
    const char *profileJSON,
    int tunFD,
    void *ctx,
    SuperOpenVPNSettingsFn onSettings,
    SuperOpenVPNDisconnectFn onDisconnect
);
void SuperOpenVPN_StopTunnel(void);
void SuperOpenVPN_GetStats(long long *rxOut, long long *txOut);

#ifdef __cplusplus
}
#endif

#endif
