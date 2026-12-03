-- Manual metadata check only: never download, install, or open links.
local M = {}
local function version(value)
    if type(value) ~= "string" or #value > 30 then return nil end
    local a, b, c = value:match("^v?(%d+)%.(%d+)%.(%d+)$")
    if not a then return nil end
    local out = {}
    for i, part in ipairs({ a, b, c }) do
        if #part > 9 or (#part > 1 and part:sub(1, 1) == "0") then return nil end
        out[i] = tonumber(part)
    end
    return out, table.concat(out, ".")
end

-- Returns -1, 0, or 1 for the installed version compared with the stable tag.
function M.compare(installed, tag)
    local a = version(installed)
    local b, stable = version(tag)
    if not a or not b then return nil end
    for i = 1, 3 do
        if a[i] ~= b[i] then return a[i] < b[i] and -1 or 1, stable end
    end
    return 0, stable
end

function M.check(owner, repo, installed, request, decode, on_result)
    local done = false
    local function finish(status, latest)
        if done then return end
        done = true
        on_result(status, latest)
    end
    if not version(installed) or type(owner) ~= "string" or type(repo) ~= "string"
        or not owner:match("^[%w][%w%-]*$") or not repo:match("^[%w][%w%.%_%-]*$") then
        finish("invalid")
        return
    end
    local function receive(_, _, response)
        if done then return end
        if type(response) ~= "table" then finish("network"); return end
        local code = tonumber(response.status)
        if code == 404 then finish("unpublished"); return end
        if code == 403 or code == 429 then finish("limited"); return end
        if not code or code == 0 then finish("network"); return end
        if code ~= 200 then finish("unavailable"); return end
        if type(response.response) ~= "string" or #response.response > 262144 then
            finish("invalid")
            return
        end
        local ok, item = pcall(decode, response.response)
        if not ok or type(item) ~= "table" or item.draft ~= false or item.prerelease ~= false then
            finish("invalid")
            return
        end
        local relation, stable = M.compare(installed, item.tag_name)
        if relation == nil then finish("invalid"); return end
        finish(relation < 0 and "available" or "current", stable)
    end
    local ok = pcall(request, "https://api.github.com/repos/" .. owner .. "/" .. repo .. "/releases/latest",
        "GET", receive, { Accept = "application/vnd.github+json", ["User-Agent"] = repo .. "-version-check",
        ["X-GitHub-Api-Version"] = "2022-11-28" }, nil, { timeout = 8, ignore_cache = true })
    if not ok then finish("network") end
end

return M
