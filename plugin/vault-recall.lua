if vim.g.loaded_vault_recall then
  return
end
vim.g.loaded_vault_recall = true

vim.api.nvim_create_user_command("VaultRecall", function(cmd)
  require("vault-recall").run({ scope = cmd.args })
end, {
  nargs = "?",
  complete = function(lead)
    return require("vault-recall").complete(lead)
  end,
  desc = "Review the due flashcards of the vault, or of one topic",
})
