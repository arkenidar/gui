-- ensure lua can find src modules in current folder
package.path = package.path .. ";./src/?.lua;./?.lua;./curl-ffi/?.lua"

local http = require("http_client") -- curl-ffi/http_client.lua

local engine = require("engine")

local W, H = 800, 600

-- State for HTTP response
local response_text = "Click 'Fetch' to load content"

-- add a centered button with a click callback (engine will center on resize)
-- counter state
local counter = 0

-- Response display label (top)
local response_label = { w = 700, h = 200, center = true, offset_y = -200, label = response_text, radius = 12, shape =
"rounded", on_click = function() end }
engine.add_button(response_label)

-- Fetch button (top center)
engine.add_button { w = 120, h = 50, center = true, offset_y = -80, label = "Fetch", radius = 12, shape = "rounded", on_click = function()
	response_label.label = "Loading..."
	local response, err = http.get("https://raw.githubusercontent.com/arkenidar/gui/refs/heads/main/README.md")
	if response then
		-- Truncate long responses for display
		local body = response.body or ""
		if #body > 500 then
			body = body:sub(1, 500) .. "..."
		end
		response_label.label = "Status: " .. response.status .. "\n" .. body
	else
		response_label.label = "Error: " .. (err or "Unknown error")
	end
end }

-- central circular label
local center_btn = { w = 120, h = 120, center = true, offset_y = 100, label = tostring(counter), radius = 999, shape =
"circle", on_click = function() end }
engine.add_button(center_btn)

-- decrement button to the left (ellipsoid)
engine.add_button { w = 90, h = 56, center = true, offset_x = -160, offset_y = 100, label = "-", radius = 28, shape = "ellipse", on_click = function()
	counter = counter - 1
	center_btn.label = tostring(counter)
end }

-- increment button to the right (ellipsoid)
engine.add_button { w = 90, h = 56, center = true, offset_x = 160, offset_y = 100, label = "+", radius = 28, shape = "ellipse", on_click = function()
	counter = counter + 1
	center_btn.label = tostring(counter)
end }

engine.run { title = "LuaJIT FFI GUI (SDL2 + Cairo)", w = W, h = H }
