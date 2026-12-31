/* edgepad.asi: reads the DualSense (Edge) itself and hands its state to Luau mods as the
 * event "edgepad:state". Read only: nothing is written to the controller or the game. */
#include <windows.h>
#include <setupapi.h>
#include <hidsdi.h>
#include <stdio.h>
#include <stddef.h>
#include "vise.h"
#include "parse.h"

static const vise_host_api_v1 *H;
static CRITICAL_SECTION lock;
static pad_t now_pad; static DWORD at; static char kind[64];
static volatile LONG quit; static int heard, changes; static uint32_t last_b;

static void say(const char *m) { vise_str_view_t v = { m, strlen(m) }; H->log(H->ctx, VISE_LOG_INFO, v); }

static HANDLE open_pad(unsigned *len, int *edge) {
    GUID g; HidD_GetHidGuid(&g);
    HDEVINFO set = SetupDiGetClassDevsW(&g, NULL, NULL, DIGCF_PRESENT | DIGCF_DEVICEINTERFACE);
    if (set == INVALID_HANDLE_VALUE) return INVALID_HANDLE_VALUE;
    HANDLE found = INVALID_HANDLE_VALUE;
    SP_DEVICE_INTERFACE_DATA it = { sizeof it };
    for (DWORD i = 0; found == INVALID_HANDLE_VALUE && SetupDiEnumDeviceInterfaces(set, NULL, &g, i, &it); i++) {
        union { SP_DEVICE_INTERFACE_DETAIL_DATA_W d; char raw[2048]; } u; u.d.cbSize = sizeof u.d;
        if (!SetupDiGetDeviceInterfaceDetailW(set, &it, &u.d, sizeof u, NULL, NULL)) continue;
        HANDLE h = CreateFileW(u.d.DevicePath, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE, NULL, OPEN_EXISTING, FILE_FLAG_OVERLAPPED, NULL);
        if (h == INVALID_HANDLE_VALUE) continue;
        HIDD_ATTRIBUTES a = { sizeof a }; PHIDP_PREPARSED_DATA pp; HIDP_CAPS c;
        if (HidD_GetAttributes(h, &a) && a.VendorID == 0x054C && (a.ProductID == 0x0DF2 || a.ProductID == 0x0CE6) && HidD_GetPreparsedData(h, &pp)) {
            if (HidP_GetCaps(pp, &c) == HIDP_STATUS_SUCCESS && c.UsagePage == 1 && c.Usage == 5) { found = h; *len = c.InputReportByteLength; *edge = a.ProductID == 0x0DF2; }
            HidD_FreePreparsedData(pp);
        }
        if (found != h) CloseHandle(h);
    }
    SetupDiDestroyDeviceInfoList(set);
    return found;
}

static DWORD WINAPI reader(void *unused) {
    (void)unused; static uint8_t buf[2048];
    HANDLE ev = CreateEventW(NULL, TRUE, FALSE, NULL);
    while (!quit) {
        unsigned len = 0; int edge = 0; HANDLE h = open_pad(&len, &edge);
        if (h == INVALID_HANDLE_VALUE || len > sizeof buf) { if (h != INVALID_HANDLE_VALUE) CloseHandle(h); Sleep(1000); continue; }
        int first = 1;
        while (!quit) {
            OVERLAPPED o = { 0 }; o.hEvent = ev; DWORD got = 0; ResetEvent(ev);
            if (!ReadFile(h, buf, len, NULL, &o) && GetLastError() != ERROR_IO_PENDING) break;
            if (WaitForSingleObject(ev, 2000) != WAIT_OBJECT_0) { CancelIo(h); GetOverlappedResult(h, &o, &got, TRUE); break; }
            if (!GetOverlappedResult(h, &o, &got, FALSE)) break;
            pad_t p;
            if (!parse(buf, got, len, &p)) continue;
            EnterCriticalSection(&lock);
            now_pad = p; at = GetTickCount();
            if (first) { snprintf(kind, sizeof kind, "%s, report 0x%02X, %u bytes", edge ? "DualSense Edge" : "DualSense", buf[0], len); first = 0; }
            LeaveCriticalSection(&lock);
        }
        CloseHandle(h); Sleep(500);
    }
    return 0;
}

static void VISE_CALL tick(void *user, double dt) {
    (void)user; (void)dt;
    pad_t p; DWORD t; char found[64];
    EnterCriticalSection(&lock);
    p = now_pad; t = at; memcpy(found, kind, sizeof found); kind[0] = 0;
    LeaveCriticalSection(&lock);
    char j[256];
    if (found[0]) { snprintf(j, sizeof j, "edgepad: reading %s", found); say(j); }
    if (!t || GetTickCount() - t > 500) return;
    if (p.b != last_b && changes < 60) { snprintf(j, sizeof j, "edgepad: buttons 0x%05X, left stick %u %u", p.b, p.lx, p.ly); say(j); changes++; }
    last_b = p.b;
    int n = snprintf(j, sizeof j, "{\"b\":%u,\"lx\":%.3f,\"ly\":%.3f,\"rx\":%.3f,\"ry\":%.3f,\"lt\":%.3f,\"rt\":%.3f}",
        p.b, axis(p.lx, 0), axis(p.ly, 1), axis(p.rx, 0), axis(p.ry, 1), p.lt / 255.0, p.rt / 255.0);
    vise_str_view_t name = { "edgepad:state", 13 }, body = { j, (size_t)n };
    H->emit_event(H->ctx, name, body, 0);
}

static void VISE_CALL listening(void *user, vise_str_view_t name, vise_str_view_t payload) {
    (void)user; (void)name; (void)payload;
    if (!heard) { heard = 1; say("edgepad: the flight mod receives the controller"); }
}

VISE_PLUGIN_ENTRY(const vise_host_api_v1 *host, vise_plugin_info_v1 *info) {
    if (!host || host->abi_major != VISE_ABI_MAJOR || host->size < offsetof(vise_host_api_v1, emit_event) + sizeof(void *)) return VISE_ERR_ABI_MISMATCH;
    H = host;
    info->size = sizeof *info; info->abi_major = 1; info->abi_minor = 3;
    info->name = (vise_str_view_t){ "edgepad", 7 }; info->version = (vise_str_view_t){ "1.0.0", 5 }; info->author = (vise_str_view_t){ "personal", 8 };
    InitializeCriticalSection(&lock);
    vise_handle_t h1, h2; vise_str_view_t back = { "edgepad:ok", 10 };
    vise_status_t s = H->register_tick(H->ctx, tick, NULL, &h1);
    if (s != VISE_OK) return s;
    H->subscribe_event(H->ctx, back, listening, NULL, &h2);
    CloseHandle(CreateThread(NULL, 0, reader, NULL, 0, NULL));
    return VISE_OK;
}

VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1 *host) { (void)host; InterlockedExchange(&quit, 1); }
