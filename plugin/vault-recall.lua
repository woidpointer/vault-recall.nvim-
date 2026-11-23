if vim.g.loaded_vault_recall then
  return
end
vim.g.loaded_vault_recall = true

vim.api.nvim_create_user_command("VaultRecall", function()
  require("vault-recall").run()
end, { desc = "Review the due flashcards of the vault" })
