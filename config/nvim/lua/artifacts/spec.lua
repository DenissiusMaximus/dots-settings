-- Validation of the table an artifact file returns (title, fps, setup / draw, flow with nodes / steps / edges).
-- validate(spec) -> list of issues { level = "error" | "warn", msg, path, value }; msg is complete ("flow.steps[2].to ...").
local schema = require("artifacts.schema")

local M = {}

local function issue(out, level, path, msg, value)
  out[#out + 1] = { level = level, path = path, value = value, msg = (path ~= "" and (path .. " ") or "") .. msg }
end

local function from_schema(out, errs)
  for _, e in ipairs(errs) do issue(out, e.level, e.path, e.msg, e.value) end
end

local function flow_issues(out, flow)
  local errs, unk = schema.check(flow, schema.flow, "flow")
  from_schema(out, errs)
  from_schema(out, unk)
  if #errs > 0 then return end -- references cannot be checked in a broken structure

  local ids, list = {}, {}
  for i, n in ipairs(flow.nodes) do
    local id = tostring(n.id)
    if ids[id] then
      issue(out, "error", ("flow.nodes[%d].id"):format(i), ("duplicates the id %q of an earlier node"):format(id), n.id)
    end
    ids[id] = true
    list[#list + 1] = id
  end
  if #flow.nodes == 0 then issue(out, "error", "flow.nodes", "is empty: a flow needs at least one node") end

  local known = table.concat(list, ", ")
  for _, kind in ipairs({ "steps", "edges" }) do
    for i, e in ipairs(flow[kind] or {}) do
      for _, k in ipairs({ "from", "to" }) do
        if not ids[tostring(e[k])] then
          issue(out, "error", ("flow.%s[%d].%s"):format(kind, i, k),
            ("refers to the unknown node %q (known ids: %s)"):format(tostring(e[k]), known), e[k])
        end
      end
    end
  end

  -- nodes without x / y that share one grid cell are drawn on top of each other
  local cells = {}
  for i, n in ipairs(flow.nodes) do
    if not (n.x or n.y) then
      local c = (n.col or 1) .. "," .. (n.row or 1)
      if cells[c] then
        issue(out, "warn", ("flow.nodes[%d]"):format(i),
          ("is in the same grid cell (col %s, row %s) as node %q: they overlap; set `col` / `row`"):format(
            n.col or 1, n.row or 1, cells[c]), tostring(n.id))
      end
      cells[c] = cells[c] or tostring(n.id)
    end
  end
end

function M.validate(spec)
  local out = {}
  if type(spec) ~= "table" then
    issue(out, "error", "", "the file must return a table, got " .. type(spec))
    return out
  end
  local errs, unk = schema.check(spec, schema.spec, "")
  for _, e in ipairs(errs) do e.path = e.path:gsub("^%.", "") end
  for _, e in ipairs(unk) do e.path = e.path:gsub("^%.", "") end
  from_schema(out, errs)
  from_schema(out, unk)
  if spec.title == nil then issue(out, "warn", "title", "is missing: give the artifact a `title = \"...\"`") end

  local has_draw, has_flow = type(spec.draw) == "function", type(spec.flow) == "table"
  if has_draw and spec.flow ~= nil then
    issue(out, "error", "draw", "an artifact has either `draw` or `flow`, not both")
  elseif not has_draw and not has_flow and spec.draw == nil and spec.flow == nil then
    issue(out, "error", "", "an artifact needs `draw = function(ui, frame) ... end` or `flow = { nodes = ... }`")
  end
  if has_flow then flow_issues(out, spec.flow) end
  return out
end

return M
