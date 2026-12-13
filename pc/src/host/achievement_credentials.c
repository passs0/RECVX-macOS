#include "achievement_credentials.h"
#include "achievement_account.h"
#include <SDL3/SDL.h>
#include <string.h>

#ifdef _WIN32
#include <windows.h>
#include <wincred.h>

static WCHAR credential_target[] = L"Project Veronica/RetroAchievements";

const char* achievement_credentials_unavailable_reason(void)
{
    /* Wine's generic credentials and their key live in the prefix registry. */
    return GetProcAddress(GetModuleHandleW(L"ntdll.dll"), "wine_get_version")
        ? "Remembered sign-in is unavailable under Wine or Proton." : NULL;
}

static size_t load_secret(char* secret, size_t capacity)
{
    PCREDENTIALW entry;
    if (!CredReadW(credential_target, CRED_TYPE_GENERIC, 0, &entry)) return 0;
    size_t length = entry->CredentialBlobSize;
    if (length && length < capacity) memcpy(secret, entry->CredentialBlob, length);
    else length = 0;
    if (entry->CredentialBlobSize) SecureZeroMemory(entry->CredentialBlob, entry->CredentialBlobSize);
    CredFree(entry);
    return length;
}

static bool save_secret(char* secret, size_t length)
{
    CREDENTIALW entry = {
        .Type = CRED_TYPE_GENERIC,
        .TargetName = credential_target,
        .CredentialBlobSize = (DWORD)length,
        .CredentialBlob = (LPBYTE)secret,
        .Persist = CRED_PERSIST_LOCAL_MACHINE
    };
    return CredWriteW(&entry, 0) != 0;
}

bool achievement_credentials_remove(void)
{
    return !achievement_credentials_unavailable_reason() &&
           (CredDeleteW(credential_target, CRED_TYPE_GENERIC, 0) || GetLastError() == ERROR_NOT_FOUND);
}

#elif defined(__linux__)
#include <sys/stat.h>
#include <unistd.h>

#define CREDENTIAL_ATTRIBUTES "application", "Project Veronica", "service", "RetroAchievements"

const char* achievement_credentials_unavailable_reason(void)
{
    /* PATH is set before launch, including when the developer launcher adds its helper. */
    static SDL_AtomicInt helper_status;
    int status = SDL_GetAtomicInt(&helper_status);
    if (!status) {
        const char* dirs = SDL_getenv("PATH");
        if (!dirs) dirs = "/bin:/usr/bin";
        status = -1;
        for (;;) {
            size_t length = strcspn(dirs, ":");
            char* path = length ? NULL : SDL_strdup("./secret-tool");
            if (length) SDL_asprintf(&path, "%.*s/secret-tool", (int)length, dirs);
            struct stat info;
            bool found = path && stat(path, &info) == 0 && S_ISREG(info.st_mode) && access(path, X_OK) == 0;
            SDL_free(path);
            if (found) { status = 1; break; }
            if (!dirs[length]) break;
            dirs += length + 1;
        }
        SDL_SetAtomicInt(&helper_status, status);
    }
    return status < 0
        ? "Remembered sign-in needs secret-tool. On Ubuntu or Debian, install libsecret-tools and restart the game."
        : NULL;
}

/* Use the desktop's native secret-tool even when the game is a 32-bit build. */
static SDL_Process* start_secret_tool(const char* const* args, bool write_input)
{
    SDL_PropertiesID props = SDL_CreateProperties();
    if (!props) return NULL;
    SDL_Process* process = NULL;
    if (SDL_SetPointerProperty(props, SDL_PROP_PROCESS_CREATE_ARGS_POINTER, (void*)args) &&
        SDL_SetNumberProperty(props, SDL_PROP_PROCESS_CREATE_STDIN_NUMBER,
                              write_input ? SDL_PROCESS_STDIO_APP : SDL_PROCESS_STDIO_NULL) &&
        SDL_SetNumberProperty(props, SDL_PROP_PROCESS_CREATE_STDOUT_NUMBER, SDL_PROCESS_STDIO_APP) &&
        SDL_SetNumberProperty(props, SDL_PROP_PROCESS_CREATE_STDERR_NUMBER, SDL_PROCESS_STDIO_NULL)) {
        process = SDL_CreateProcessWithProperties(props);
    }
    SDL_DestroyProperties(props);
    return process;
}

static bool wait_for_secret_tool(SDL_Process* process)
{
    Uint64 deadline = SDL_GetTicks() + 15000;
    int status = -1;
    while (!SDL_WaitProcess(process, false, &status)) {
        if (SDL_GetTicks() >= deadline) {
            if (SDL_KillProcess(process, true)) SDL_WaitProcess(process, true, NULL);
            return false;
        }
        SDL_Delay(10);
    }
    return status == 0;
}

static size_t load_secret(char* secret, size_t capacity)
{
    const char* args[] = { "secret-tool", "lookup", CREDENTIAL_ATTRIBUTES, NULL };
    SDL_Process* process = start_secret_tool(args, false);
    if (!process) return 0;
    size_t length = 0;
    if (wait_for_secret_tool(process)) {
        SDL_IOStream* output = SDL_GetProcessOutput(process);
        while (output && length < capacity) {
            size_t read = SDL_ReadIO(output, secret + length, capacity - length);
            if (!read) break;
            length += read;
        }
        if (!output || length == capacity || SDL_GetIOStatus(output) != SDL_IO_STATUS_EOF) length = 0;
    }
    SDL_DestroyProcess(process);
    return length;
}

static bool save_secret(char* secret, size_t length)
{
    const char* args[] = { "secret-tool", "store", "--label=Project Veronica (RetroAchievements)",
                           CREDENTIAL_ATTRIBUTES, NULL };
    SDL_Process* process = start_secret_tool(args, true);
    if (!process) return false;
    SDL_IOStream* input = SDL_GetProcessInput(process);
    bool sent = input && SDL_WriteIO(input, secret, length) == length;
    if (input) SDL_CloseIO(input);
    bool saved = wait_for_secret_tool(process);
    SDL_DestroyProcess(process);
    return sent && saved;
}

bool achievement_credentials_remove(void)
{
    const char* args[] = { "secret-tool", "clear", CREDENTIAL_ATTRIBUTES, NULL };
    SDL_Process* process = start_secret_tool(args, false);
    if (!process) return false;
    bool removed = wait_for_secret_tool(process);
    SDL_DestroyProcess(process);
    return removed;
}

#elif defined(__APPLE__)
#include <CoreFoundation/CoreFoundation.h>
#include <Security/Security.h>

static CFStringRef kc_service = CFSTR("com.recvx.macos.retroachievements");
static CFStringRef kc_account = CFSTR("RetroAchievements");

const char* achievement_credentials_unavailable_reason(void) { return NULL; }

static CFDictionaryRef kc_query(Boolean return_data)
{
    const void* keys[4] = { kSecClass, kSecAttrService, kSecAttrAccount, kSecReturnData };
    const void* vals[4] = { kSecClassGenericPassword, kc_service, kc_account, kCFBooleanTrue };
    return CFDictionaryCreate(kCFAllocatorDefault, keys, vals, return_data ? 4 : 3,
                              &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
}

static size_t load_secret(char* secret, size_t capacity)
{
    CFDictionaryRef q = kc_query(true);
    CFTypeRef result = NULL;
    if (!q) return 0;
    OSStatus st = SecItemCopyMatching(q, &result);
    CFRelease(q);
    if (st != errSecSuccess || !result) return 0;
    CFIndex len = CFDataGetLength((CFDataRef)result);
    size_t out = (len > 0 && (size_t)len < capacity) ? (size_t)len : 0;
    if (out) memcpy(secret, CFDataGetBytePtr((CFDataRef)result), out);
    CFRelease(result);
    return out;
}

static bool save_secret(char* secret, size_t length)
{
    CFDataRef data = CFDataCreate(kCFAllocatorDefault, (const UInt8*)secret, (CFIndex)length);
    CFDictionaryRef q = kc_query(false);
    if (!data || !q) { if (data) CFRelease(data); if (q) CFRelease(q); return false; }

    const void* upd_keys[1] = { kSecValueData };
    const void* upd_vals[1] = { data };
    CFDictionaryRef upd = CFDictionaryCreate(kCFAllocatorDefault, upd_keys, upd_vals, 1,
                                             &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    OSStatus st = upd ? SecItemUpdate(q, upd) : errSecAllocate;
    if (upd) CFRelease(upd);
    if (st == errSecItemNotFound) {
        const void* add_keys[4] = { kSecClass, kSecAttrService, kSecAttrAccount, kSecValueData };
        const void* add_vals[4] = { kSecClassGenericPassword, kc_service, kc_account, data };
        CFDictionaryRef add = CFDictionaryCreate(kCFAllocatorDefault, add_keys, add_vals, 4,
                                                 &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        st = add ? SecItemAdd(add, NULL) : errSecAllocate;
        if (add) CFRelease(add);
    }
    CFRelease(q);
    CFRelease(data);
    return st == errSecSuccess;
}

bool achievement_credentials_remove(void)
{
    CFDictionaryRef q = kc_query(false);
    if (!q) return false;
    OSStatus st = SecItemDelete(q);
    CFRelease(q);
    return st == errSecSuccess || st == errSecItemNotFound;
}

#else
const char* achievement_credentials_unavailable_reason(void) { return "No system credential store is available in this build."; }
bool achievement_credentials_remove(void) { return false; }
static size_t load_secret(char* secret, size_t capacity) { (void)secret; (void)capacity; return 0; }
static bool save_secret(char* secret, size_t length) { (void)secret; (void)length; return false; }
#endif

/* Store both fields as one credential so the username and token update together. */
bool achievement_credentials_load(AchievementCredentials* credentials)
{
    if (achievement_credentials_unavailable_reason()) return false;
    char secret[sizeof *credentials];
    size_t length = load_secret(secret, sizeof secret);
    const char* separator = memchr(secret, '\n', length);
    bool valid = false;
    if (separator && !memchr(secret, '\0', length) && !memchr(secret, '\r', length)) {
        size_t user_length = (size_t)(separator - secret);
        size_t token_length = length - user_length - 1;
        if (user_length && user_length < sizeof credentials->username &&
            token_length && token_length < sizeof credentials->token &&
            !memchr(separator + 1, '\n', token_length)) {
            memcpy(credentials->username, secret, user_length);
            credentials->username[user_length] = '\0';
            memcpy(credentials->token, separator + 1, token_length);
            credentials->token[token_length] = '\0';
            valid = true;
        }
    }
    achievement_account_clear(secret, sizeof secret);
    return valid;
}

bool achievement_credentials_save(const char* username, const char* token)
{
    if (achievement_credentials_unavailable_reason() || !*username || !*token ||
        strpbrk(username, "\r\n") || strpbrk(token, "\r\n")) return false;
    char secret[sizeof(AchievementCredentials)];
    int length = SDL_snprintf(secret, sizeof secret, "%s\n%s", username, token);
    bool saved = length > 0 && (size_t)length < sizeof secret && save_secret(secret, (size_t)length);
    achievement_account_clear(secret, sizeof secret);
    return saved;
}
