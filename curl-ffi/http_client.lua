local ffi = require("ffi")
local curl = require("curl_ffi")

local HttpClient = {}
HttpClient.__index = HttpClient

-- Create a new HTTP client instance
function HttpClient.new(options)
    options = options or {}
    local self = setmetatable({}, HttpClient)

    self.timeout = options.timeout or 30
    self.connect_timeout = options.connect_timeout or 10
    self.follow_redirects = options.follow_redirects ~= false
    self.max_redirects = options.max_redirects or 10
    self.user_agent = options.user_agent or "LuaJIT-HTTP-Client/1.0"
    self.verify_ssl = options.verify_ssl ~= false
    self.verbose = options.verbose or false

    return self
end

-- Internal method to create a response buffer
local buffer_counter = 0

local function create_buffer()
    buffer_counter = buffer_counter + 1
    local buffer_id = buffer_counter
    curl.buffer_storage[buffer_id] = {}
    return buffer_id, curl.buffer_storage[buffer_id]
end

local function free_buffer(buffer_id)
    curl.buffer_storage[buffer_id] = nil
end

-- Internal method to perform HTTP request
function HttpClient:_request(method, url, options)
    options = options or {}

    local handle = curl.init()
    if handle == nil then
        return nil, "Failed to initialize CURL"
    end

    -- Create response buffers
    local body_id, body_buffer = create_buffer()
    local headers_id, headers_buffer = create_buffer()

    -- Set URL
    curl.setopt(handle, ffi.C.CURLOPT_URL, url)

    -- Set method and body
    if method == "GET" then
        curl.setopt(handle, ffi.C.CURLOPT_HTTPGET, 1)
    elseif method == "POST" then
        curl.setopt(handle, ffi.C.CURLOPT_POST, 1)
        if options.body then
            curl.setopt(handle, ffi.C.CURLOPT_POSTFIELDS, options.body)
            curl.setopt(handle, ffi.C.CURLOPT_POSTFIELDSIZE, #options.body)
        end
    elseif method == "PUT" then
        curl.setopt(handle, ffi.C.CURLOPT_CUSTOMREQUEST, "PUT")
        if options.body then
            curl.setopt(handle, ffi.C.CURLOPT_POSTFIELDS, options.body)
            curl.setopt(handle, ffi.C.CURLOPT_POSTFIELDSIZE, #options.body)
        end
    elseif method == "DELETE" then
        curl.setopt(handle, ffi.C.CURLOPT_CUSTOMREQUEST, "DELETE")
    elseif method == "HEAD" then
        curl.setopt(handle, ffi.C.CURLOPT_NOBODY, 1)
    elseif method == "PATCH" then
        curl.setopt(handle, ffi.C.CURLOPT_CUSTOMREQUEST, "PATCH")
        if options.body then
            curl.setopt(handle, ffi.C.CURLOPT_POSTFIELDS, options.body)
            curl.setopt(handle, ffi.C.CURLOPT_POSTFIELDSIZE, #options.body)
        end
    end

    -- Set callbacks
    curl.setopt(handle, ffi.C.CURLOPT_WRITEFUNCTION, curl.write_callback)
    curl.setopt(handle, ffi.C.CURLOPT_WRITEDATA, ffi.cast("void*", body_id))
    curl.setopt(handle, ffi.C.CURLOPT_HEADERFUNCTION, curl.write_callback)
    curl.setopt(handle, ffi.C.CURLOPT_HEADERDATA, ffi.cast("void*", headers_id))

    -- Set options
    curl.setopt(handle, ffi.C.CURLOPT_TIMEOUT, options.timeout or self.timeout)
    curl.setopt(handle, ffi.C.CURLOPT_CONNECTTIMEOUT, options.connect_timeout or self.connect_timeout)
    curl.setopt(handle, ffi.C.CURLOPT_FOLLOWLOCATION, (options.follow_redirects ~= nil and options.follow_redirects or self.follow_redirects) and 1 or 0)
    curl.setopt(handle, ffi.C.CURLOPT_MAXREDIRS, options.max_redirects or self.max_redirects)
    curl.setopt(handle, ffi.C.CURLOPT_USERAGENT, options.user_agent or self.user_agent)
    curl.setopt(handle, ffi.C.CURLOPT_SSL_VERIFYPEER, (options.verify_ssl ~= nil and options.verify_ssl or self.verify_ssl) and 1 or 0)
    curl.setopt(handle, ffi.C.CURLOPT_SSL_VERIFYHOST, (options.verify_ssl ~= nil and options.verify_ssl or self.verify_ssl) and 2 or 0)
    curl.setopt(handle, ffi.C.CURLOPT_VERBOSE, (options.verbose or self.verbose) and 1 or 0)
    curl.setopt(handle, ffi.C.CURLOPT_NOSIGNAL, 1)

    -- Set custom headers
    local header_list = nil
    if options.headers then
        for name, value in pairs(options.headers) do
            local header_str = name .. ": " .. value
            header_list = curl.slist_append(header_list, header_str)
        end
        curl.setopt(handle, ffi.C.CURLOPT_HTTPHEADER, header_list)
    end

    -- Perform request
    local result = curl.perform(handle)

    -- Get response info
    local response = {
        status = 0,
        headers = {},
        body = "",
        error = nil,
        url = url,
    }

    if result == ffi.C.CURLE_OK then
        -- Get status code
        local status_ptr = ffi.new("long[1]")
        curl.getinfo(handle, ffi.C.CURLINFO_RESPONSE_CODE, status_ptr)
        response.status = tonumber(status_ptr[0])

        -- Get effective URL
        local url_ptr = ffi.new("char*[1]")
        curl.getinfo(handle, ffi.C.CURLINFO_EFFECTIVE_URL, url_ptr)
        if url_ptr[0] ~= nil then
            response.url = ffi.string(url_ptr[0])
        end

        -- Get content type
        local content_type_ptr = ffi.new("char*[1]")
        curl.getinfo(handle, ffi.C.CURLINFO_CONTENT_TYPE, content_type_ptr)
        if content_type_ptr[0] ~= nil then
            response.content_type = ffi.string(content_type_ptr[0])
        end

        -- Parse headers
        local headers_str = table.concat(headers_buffer, "")
        for line in headers_str:gmatch("[^\r\n]+") do
            local name, value = line:match("^([^:]+):%s*(.+)$")
            if name and value then
                name = name:lower()
                response.headers[name] = value
            end
        end

        -- Get body
        response.body = table.concat(body_buffer, "")
    else
        response.error = curl.strerror(result)
    end

    -- Cleanup
    if header_list then
        curl.slist_free(header_list)
    end
    curl.cleanup(handle)
    free_buffer(body_id)
    free_buffer(headers_id)

    if result ~= ffi.C.CURLE_OK then
        return nil, response.error, response
    end

    return response
end

-- HTTP method helpers
function HttpClient:get(url, options)
    return self:_request("GET", url, options)
end

function HttpClient:post(url, options)
    return self:_request("POST", url, options)
end

function HttpClient:put(url, options)
    return self:_request("PUT", url, options)
end

function HttpClient:delete(url, options)
    return self:_request("DELETE", url, options)
end

function HttpClient:head(url, options)
    return self:_request("HEAD", url, options)
end

function HttpClient:patch(url, options)
    return self:_request("PATCH", url, options)
end

-- Convenience function for JSON requests
function HttpClient:json(method, url, data, options)
    options = options or {}
    options.headers = options.headers or {}
    options.headers["Content-Type"] = "application/json"
    options.headers["Accept"] = "application/json"

    if data then
        local json_ok, json = pcall(require, "cjson")
        if json_ok then
            options.body = json.encode(data)
        else
            return nil, "cjson not available for JSON encoding"
        end
    end

    local response, err = self:_request(method, url, options)

    if response and response.body and #response.body > 0 then
        local json_ok, json = pcall(require, "cjson")
        if json_ok then
            local ok, decoded = pcall(json.decode, response.body)
            if ok then
                response.json = decoded
            end
        end
    end

    return response, err
end

-- Module-level convenience functions
local default_client = HttpClient.new()

local M = {
    new = HttpClient.new,
    version = curl.version,
}

function M.get(url, options)
    return default_client:get(url, options)
end

function M.post(url, options)
    return default_client:post(url, options)
end

function M.put(url, options)
    return default_client:put(url, options)
end

function M.delete(url, options)
    return default_client:delete(url, options)
end

function M.head(url, options)
    return default_client:head(url, options)
end

function M.patch(url, options)
    return default_client:patch(url, options)
end

function M.json(method, url, data, options)
    return default_client:json(method, url, data, options)
end

return M
