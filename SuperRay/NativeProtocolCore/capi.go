package main

/*
#include <stdlib.h>

typedef void (*SuperOpenVPNSettingsFn)(void *ctx, const char *settingsJSON);
typedef void (*SuperOpenVPNDisconnectFn)(void *ctx, const char *reason);

static inline void invoke_ovpn_settings(SuperOpenVPNSettingsFn fn, void *ctx, const char *json) {
    if (fn != NULL) {
        fn(ctx, json);
    }
}

static inline void invoke_ovpn_disconnect(SuperOpenVPNDisconnectFn fn, void *ctx, const char *reason) {
    if (fn != NULL) {
        fn(ctx, reason);
    }
}
*/
import "C"
import (
	"encoding/json"
	"sync"
	"sync/atomic"
	"unsafe"

	"superray/nativecore/internal/openvpn"
)

var (
	instMu      sync.Mutex
	nextInstID  atomic.Int32
	activeInsts = make(map[int32]*EngineInstance)

	ovpnMu     sync.Mutex
	activeOVPN *openvpn.ActiveTunnel
)

func cJSONReply(obj map[string]any) *C.char {
	b, _ := json.Marshal(obj)
	return C.CString(string(b))
}

// ============================================================================
// 1. SuperExtraCore C ABI (TUIC v5 / AnyTLS / ShadowTLS v3 / SSH Tunnel)
// ============================================================================

//export SuperExtraCore_Version
func SuperExtraCore_Version() *C.char {
	return C.CString(EngineVersion)
}

//export SuperExtraCore_TestConfig
func SuperExtraCore_TestConfig(configJSON *C.char) *C.char {
	raw := C.GoString(configJSON)
	servers, outbounds, _, err := ParseAndBuildConfig(raw)
	for _, s := range servers {
		_ = s.Close()
	}
	for _, o := range outbounds {
		_ = o.Close()
	}
	if err != nil {
		return cJSONReply(map[string]any{"ok": false, "error": err.Error()})
	}
	return cJSONReply(map[string]any{"ok": true})
}

//export SuperExtraCore_StartInstance
func SuperExtraCore_StartInstance(configJSON *C.char) *C.char {
	raw := C.GoString(configJSON)
	inst, err := StartEngineInstance(raw)
	if err != nil {
		return cJSONReply(map[string]any{"ok": false, "error": err.Error()})
	}
	id := nextInstID.Add(1)
	instMu.Lock()
	activeInsts[id] = inst
	instMu.Unlock()
	return cJSONReply(map[string]any{"ok": true, "id": id})
}

//export SuperExtraCore_StopInstance
func SuperExtraCore_StopInstance(instanceID C.int) *C.char {
	id := int32(instanceID)
	instMu.Lock()
	inst, ok := activeInsts[id]
	if ok {
		delete(activeInsts, id)
	}
	instMu.Unlock()
	if ok && inst != nil {
		inst.Close()
	}
	return cJSONReply(map[string]any{"ok": true})
}

//export SuperExtraCore_StopAll
func SuperExtraCore_StopAll() {
	instMu.Lock()
	list := make([]*EngineInstance, 0, len(activeInsts))
	for id, inst := range activeInsts {
		list = append(list, inst)
		delete(activeInsts, id)
	}
	instMu.Unlock()
	for _, inst := range list {
		if inst != nil {
			inst.Close()
		}
	}
}

//export SuperExtraCore_PingOutbound
func SuperExtraCore_PingOutbound(outboundJSON *C.char, testURL *C.char, timeoutMs C.int) *C.char {
	ms, err := ProbeOutboundHTTP204(C.GoString(outboundJSON), C.GoString(testURL), int(timeoutMs))
	if err != nil {
		return cJSONReply(map[string]any{"ok": false, "error": err.Error()})
	}
	return cJSONReply(map[string]any{"ok": true, "delayMs": ms})
}

//export SuperExtraCore_FreeString
func SuperExtraCore_FreeString(ptr *C.char) {
	if ptr != nil {
		C.free(unsafe.Pointer(ptr))
	}
}

// ============================================================================
// 2. SuperOpenVPN C ABI (SuperRay Clean-Room Native OpenVPN L3 Engine)
// ============================================================================

//export SuperOpenVPN_Version
func SuperOpenVPN_Version() *C.char {
	return C.CString("SuperRay-OpenVPN 1.0.0")
}

//export SuperOpenVPN_CompileProfile
func SuperOpenVPN_CompileProfile(ovpnText *C.char, profileName *C.char, username *C.char, password *C.char) *C.char {
	prof, err := openvpn.ParseAndValidateOVPN(
		C.GoString(ovpnText),
		C.GoString(profileName),
		C.GoString(username),
		C.GoString(password),
	)
	if err != nil {
		return cJSONReply(map[string]any{"ok": false, "error": err.Error()})
	}
	profJSON, err := prof.ToJSON()
	if err != nil {
		return cJSONReply(map[string]any{"ok": false, "error": err.Error()})
	}
	ep := prof.Remotes[0]
	return cJSONReply(map[string]any{
		"ok":          true,
		"profileJSON": profJSON,
		"host":        ep.Host,
		"port":        ep.Port,
		"proto":       ep.Proto,
	})
}

//export SuperOpenVPN_StartTunnel
func SuperOpenVPN_StartTunnel(
	profileJSON *C.char,
	tunFD C.int,
	ctx unsafe.Pointer,
	onSettings C.SuperOpenVPNSettingsFn,
	onDisconnect C.SuperOpenVPNDisconnectFn,
) *C.char {
	SuperOpenVPN_StopTunnel()

	tun, err := openvpn.StartTunnel(C.GoString(profileJSON), int(tunFD), openvpn.TunnelCallbacks{
		OnNetworkSettings: func(s openvpn.DynamicTunnelSettings) {
			if onSettings == nil {
				return
			}
			b, err := json.Marshal(s)
			if err != nil {
				return
			}
			cStr := C.CString(string(b))
			defer C.free(unsafe.Pointer(cStr))
			C.invoke_ovpn_settings(onSettings, ctx, cStr)
		},
		OnDisconnect: func(reason string) {
			if onDisconnect == nil {
				return
			}
			cStr := C.CString(reason)
			defer C.free(unsafe.Pointer(cStr))
			C.invoke_ovpn_disconnect(onDisconnect, ctx, cStr)
		},
	})
	if err != nil {
		return cJSONReply(map[string]any{"ok": false, "error": err.Error()})
	}

	ovpnMu.Lock()
	activeOVPN = tun
	ovpnMu.Unlock()
	return cJSONReply(map[string]any{"ok": true})
}

//export SuperOpenVPN_StopTunnel
func SuperOpenVPN_StopTunnel() {
	ovpnMu.Lock()
	cur := activeOVPN
	activeOVPN = nil
	ovpnMu.Unlock()
	if cur != nil {
		cur.Stop()
	}
}

//export SuperOpenVPN_GetStats
func SuperOpenVPN_GetStats(rxOut *C.longlong, txOut *C.longlong) {
	ovpnMu.Lock()
	cur := activeOVPN
	ovpnMu.Unlock()
	var rx, tx int64
	if cur != nil {
		rx, tx = cur.Stats()
	}
	if rxOut != nil {
		*rxOut = C.longlong(rx)
	}
	if txOut != nil {
		*txOut = C.longlong(tx)
	}
}

func main() {}
