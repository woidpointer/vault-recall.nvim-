local M = {}

M.FIXTURES = vim.fn.fnamemodify("tests/fixtures/vault", ":p"):gsub("/$", "")

--- Copies the fixture vault into a new temp dir and returns its path.
---@param name string|nil  folder name inside the temp dir
function M.copy_vault(name)
  local root = vim.fn.tempname()
  vim.fn.mkdir(root, "p")
  local dest = root .. "/" .. (name or "vault")
  vim.fn.system({ "cp", "-r", M.FIXTURES, dest })
  assert(vim.v.shell_error == 0, "copy failed")
  return dest
end

function M.read(path)
  local f = assert(io.open(path, "rb"))
  local t = f:read("*a")
  f:close()
  return t
end

function M.write(path, text)
  local f = assert(io.open(path, "wb"))
  f:write(text)
  f:close()
end

return M
