vim.pack.add {
  { src = 'https://github.com/rose-pine/neovim', name = 'rose-pine' },
}

vim.o.background = 'dark'
require('rose-pine').setup {
  variant = 'main', -- dark; coordinates with the cherry-blossom terminal image
  dark_variant = 'main',
  -- Transparent background so Ghostty's background image shows through the
  -- editor
  styles = { transparency = true },
}
vim.cmd.colorscheme 'rose-pine'

-- Rose Pine gives inlay hints a solid background, which shows as an opaque box
-- over Ghostty's background image (see styles.transparency above). Drop the bg
-- and keep a dim italic fg so hints stay distinct from real code.
vim.api.nvim_set_hl(0, 'LspInlayHint', { fg = '#6e6a86', bg = 'NONE', italic = true })

-- Make diff backgrounds read clearly as GitHub-style green/red (used by
-- diffview, octo review, fugitive, :diffsplit)
vim.api.nvim_set_hl(0, 'DiffAdd', { bg = '#2f4436' })
-- No fg here: diffview copies DiffDelete's fg+bg onto real deleted lines
-- (DiffviewDiffAddAsDelete), so a dim fg makes deleted code unreadable
vim.api.nvim_set_hl(0, 'DiffDelete', { bg = '#5a3138' })
-- Dim only diffview's filler lines (the ---- padding), not deleted text
vim.api.nvim_set_hl(0, 'DiffviewDiffDelete', { bg = '#4c2f33', fg = '#5a3f44' })
vim.api.nvim_set_hl(0, 'DiffChange', { bg = '#2e3d45' })
vim.api.nvim_set_hl(0, 'DiffText', { bg = '#3f545c', bold = true })


-- Transparency also empties NormalFloat, so LSP hover text was floating over the
-- terminal image. lsp.lua points hover windows at these solid variants.
vim.api.nvim_set_hl(0, 'HoverNormal', { fg = '#e0def4', bg = '#1f1d2e' })
vim.api.nvim_set_hl(0, 'HoverBorder', { fg = '#6e6a86', bg = '#1f1d2e' })
