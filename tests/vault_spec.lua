local vault = require("vault-recall.vault")

describe("vault.resolve", function()
  after_each(function()
    _G.Obsidian = nil
    package.loaded.obsidian = nil
    package.preload.obsidian = nil
  end)

  it("expands ~ in the configured path", function()
    assert.are.equal(vim.fn.expand("~/x"), vault.resolve({ vault = "~/x" }))
  end)

  it("reads Obsidian.dir when no vault is set", function()
    package.preload.obsidian = function()
      return {}
    end
    _G.Obsidian = { dir = "/tmp/a" }
    assert.are.equal("/tmp/a", vault.resolve({}))
  end)

  it("follows a workspace switch", function()
    package.preload.obsidian = function()
      return {}
    end
    _G.Obsidian = { dir = "/tmp/a" }
    vault.resolve({})
    _G.Obsidian.dir = "/tmp/b"
    assert.are.equal("/tmp/b", vault.resolve({}))
  end)

  it("converts a path object with tostring()", function()
    package.preload.obsidian = function()
      return {}
    end
    _G.Obsidian = { dir = setmetatable({}, { __tostring = function() return "/tmp/obj" end }) }
    assert.are.equal("/tmp/obj", vault.resolve({}))
  end)

  it("returns an error without vault and without obsidian.nvim", function()
    local path, err = vault.resolve({})
    assert.is_nil(path)
    assert.are.equal("vault-recall: no vault. Set `vault` in setup() or install obsidian.nvim.", err)
  end)
end)
