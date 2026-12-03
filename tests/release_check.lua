local M = require "scripts.release_check"

assert(M.compare("0.2.9", "v0.2.10") == -1)
assert(M.compare("1.0.0", "v0.22.99") == 1)
assert(M.compare("1.2.3", "v1.2.3") == 0)
for _, value in ipairs({ "1", "1.2", "01.2.3", "V1.2.3", "1.2.3-rc.1", "1.2.3+build",
    " 1.2.3 ", "v1.2.3\n", "1000000000.1.1" }) do
    assert(M.compare("1.2.3", value) == nil, value)
end

local function check(response, decoded, expected, version, request_error)
    local calls, results = 0, 0
    local called_url, called_method, called_headers, called_body, called_options
    local got_status, got_version
    M.check("Magral", "EON", "0.2.1",
        function(url, method, cb, headers, body, options)
            calls = calls + 1
            called_url, called_method, called_headers, called_body, called_options =
                url, method, headers, body, options
            if request_error then error("offline") end
            cb(nil, nil, response)
            cb(nil, nil, response)
        end,
        function(raw)
            assert(raw == "json")
            if decoded == false then error("bad JSON") end
            return decoded
        end,
        function(status, latest)
            results = results + 1
            got_status, got_version = status, latest
        end)
    assert(calls == 1 and results == 1)
    assert(called_url == "https://api.github.com/repos/Magral/EON/releases/latest")
    assert(called_method == "GET" and called_body == nil and called_headers.Accept and called_headers["User-Agent"])
    assert(called_options.timeout == 8 and called_options.path == nil)
    assert(got_status == expected and got_version == version,
        tostring(got_status) .. " / " .. tostring(got_version))
end

local remote = { tag_name = "v0.2.10", draft = false, prerelease = false,
    assets = setmetatable({}, { __index = function() error("update check read an asset") end }) }
local ok = { status = 200, response = "json" }
check(ok, remote, "available", "0.2.10")
remote.tag_name = "v0.2.1"
check(ok, remote, "current", "0.2.1")
remote.prerelease = true
check(ok, remote, "invalid")
remote.prerelease, remote.draft = false, true
check(ok, remote, "invalid")
check(ok, false, "invalid")
check({ status = 200, response = string.rep("x", 262145) }, nil, "invalid")
check({ status = 404 }, nil, "unpublished")
check({ status = 403 }, nil, "limited")
check({ status = 429 }, nil, "limited")
check({ status = 0 }, nil, "network")
check(nil, nil, "network", nil, true)
check({ status = 503 }, nil, "unavailable")
print("Version check: stable semver, request shape, status handling and no asset access")
