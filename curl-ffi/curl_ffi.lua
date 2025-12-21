local ffi = require("ffi")

-- libcurl FFI bindings for LuaJIT
ffi.cdef[[
    // CURL types
    typedef void CURL;
    typedef void CURLM;
    typedef void curl_slist;
    typedef int CURLcode;
    typedef int CURLMcode;

    // CURL options
    typedef enum {
        CURLOPT_URL = 10002,
        CURLOPT_WRITEFUNCTION = 20011,
        CURLOPT_WRITEDATA = 10001,
        CURLOPT_READFUNCTION = 20012,
        CURLOPT_READDATA = 10009,
        CURLOPT_HEADERFUNCTION = 20079,
        CURLOPT_HEADERDATA = 10029,
        CURLOPT_FOLLOWLOCATION = 52,
        CURLOPT_MAXREDIRS = 68,
        CURLOPT_TIMEOUT = 13,
        CURLOPT_CONNECTTIMEOUT = 78,
        CURLOPT_USERAGENT = 10018,
        CURLOPT_HTTPHEADER = 10023,
        CURLOPT_POST = 47,
        CURLOPT_POSTFIELDS = 10015,
        CURLOPT_POSTFIELDSIZE = 60,
        CURLOPT_CUSTOMREQUEST = 10036,
        CURLOPT_HTTPGET = 80,
        CURLOPT_NOBODY = 44,
        CURLOPT_UPLOAD = 46,
        CURLOPT_PUT = 54,
        CURLOPT_INFILESIZE = 14,
        CURLOPT_SSL_VERIFYPEER = 64,
        CURLOPT_SSL_VERIFYHOST = 81,
        CURLOPT_VERBOSE = 41,
        CURLOPT_NOSIGNAL = 99,
    } CURLoption;

    // CURL info types
    typedef enum {
        CURLINFO_RESPONSE_CODE = 0x200002,
        CURLINFO_EFFECTIVE_URL = 0x100001,
        CURLINFO_TOTAL_TIME = 0x300003,
        CURLINFO_CONTENT_TYPE = 0x100012,
    } CURLINFO;

    // CURL error codes
    enum {
        CURLE_OK = 0,
        CURLE_FAILED_INIT = 2,
        CURLE_URL_MALFORMAT = 3,
        CURLE_COULDNT_RESOLVE_HOST = 6,
        CURLE_COULDNT_CONNECT = 7,
        CURLE_HTTP_RETURNED_ERROR = 22,
        CURLE_WRITE_ERROR = 23,
        CURLE_OPERATION_TIMEDOUT = 28,
        CURLM_OK = 0,
    };

    // Core functions
    CURL* curl_easy_init(void);
    void curl_easy_cleanup(CURL* curl);
    CURLcode curl_easy_setopt(CURL* curl, CURLoption option, ...);
    CURLcode curl_easy_perform(CURL* curl);
    CURLcode curl_easy_getinfo(CURL* curl, CURLINFO info, ...);
    const char* curl_easy_strerror(CURLcode code);
    void curl_easy_reset(CURL* curl);

    // Global init/cleanup
    CURLcode curl_global_init(long flags);
    void curl_global_cleanup(void);

    // String list functions
    curl_slist* curl_slist_append(curl_slist* list, const char* string);
    void curl_slist_free_all(curl_slist* list);

    // Version info
    char* curl_version(void);
]]

-- Load libcurl
local curl_lib
local function load_curl()
    if ffi.os == "Windows" then
        -- Try common Windows libcurl names
        local libs = {"libcurl.dll", "libcurl-4.dll", "curl.dll"}
        for _, lib in ipairs(libs) do
            local ok, loaded = pcall(ffi.load, lib)
            if ok then
                curl_lib = loaded
                return curl_lib
            end
        end
        error("Could not load libcurl on Windows. Tried: " .. table.concat(libs, ", "))
    elseif ffi.os == "Linux" then
        local ok, loaded = pcall(ffi.load, "curl")
        if ok then
            curl_lib = loaded
            return curl_lib
        end
        error("Could not load libcurl on Linux")
    elseif ffi.os == "OSX" then
        local ok, loaded = pcall(ffi.load, "curl")
        if ok then
            curl_lib = loaded
            return curl_lib
        end
        error("Could not load libcurl on macOS")
    else
        error("Unsupported OS: " .. ffi.os)
    end
end

curl_lib = load_curl()

-- Initialize libcurl globally
local CURL_GLOBAL_ALL = 3
curl_lib.curl_global_init(CURL_GLOBAL_ALL)

-- Buffer storage for callbacks
local buffer_storage = {}

-- Callback for writing response data
local write_callback = ffi.cast("size_t (*)(char*, size_t, size_t, void*)",
    function(ptr, size, nmemb, userdata)
        local realsize = size * nmemb
        local str = ffi.string(ptr, realsize)

        -- Get buffer ID from userdata
        local buffer_id = tonumber(ffi.cast("intptr_t", userdata))
        local buf_table = buffer_storage[buffer_id]
        if buf_table then
            table.insert(buf_table, str)
        end

        return realsize
    end
)

-- Module exports
local M = {
    lib = curl_lib,
    write_callback = write_callback,
    buffer_storage = buffer_storage,
}

-- Initialize a new CURL handle
function M.init()
    return curl_lib.curl_easy_init()
end

-- Cleanup a CURL handle
function M.cleanup(curl)
    curl_lib.curl_easy_cleanup(curl)
end

-- Set option
function M.setopt(curl, option, value)
    return curl_lib.curl_easy_setopt(curl, option, value)
end

-- Perform request
function M.perform(curl)
    return curl_lib.curl_easy_perform(curl)
end

-- Get info
function M.getinfo(curl, info, ...)
    return curl_lib.curl_easy_getinfo(curl, info, ...)
end

-- Get error string
function M.strerror(code)
    return ffi.string(curl_lib.curl_easy_strerror(code))
end

-- Create header list
function M.slist_append(list, str)
    return curl_lib.curl_slist_append(list, str)
end

-- Free header list
function M.slist_free(list)
    curl_lib.curl_slist_free_all(list)
end

-- Get version
function M.version()
    return ffi.string(curl_lib.curl_version())
end

-- Global cleanup (call on exit)
function M.global_cleanup()
    curl_lib.curl_global_cleanup()
end

return M
