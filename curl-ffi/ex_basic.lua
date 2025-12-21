local http = require("http_client")

local response, err = http.get("https://arkenidar.com/meditate/liberating-prayer.md")
if response then
    print("Status: " .. response.status)
    print("Response Body: \n\n" .. response.body)
else
    print("Error: " .. err)
end
print("-----------------------------------------")