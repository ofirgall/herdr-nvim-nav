-- herdr-nvim-nav -- OSC 7501 status forwarding.
--
-- An agent running in a Neovim :terminal reports its status with OSC 7501.
-- Neovim swallows that sequence (TermRequest), so herdr never sees it. Re-emit
-- it on Neovim's own outer terminal with nvim_ui_send (Neovim 0.12+) so the herdr
-- terminal running Neovim shows the agent's status.

local M = {}

local CLEAR = '\27]7501;state=clear\27\\'
local ST = '\27\\'
-- What herdr-core answers to the `OSC 7501 ; ?` probe (ghostty stream_terminal).
local PROBE_REPLY = '\27]7501;?:states=idle,working,done,blocked,error:kinds=permission,question,auth'

local warned = false

function M.setup()
  -- Only inside a herdr-core terminal.
  local terminal_id = vim.env.HC_TERMINAL_ID
  if terminal_id == nil or terminal_id == '' then
    return
  end

  if not vim.api.nvim_ui_send then
    if not warned then
      warned = true
      vim.notify('herdr-nvim-nav: OSC 7501 forwarding needs Neovim 0.12+ (nvim_ui_send)', vim.log.levels.WARN)
    end
    return
  end

  local group = vim.api.nvim_create_augroup('herdr-7501', { clear = true })

  vim.api.nvim_create_autocmd('TermRequest', {
    group = group,
    desc = 'Forward OSC 7501 to the outer terminal',
    callback = function(ev)
      local seq = ev.data and ev.data.sequence
      -- Neovim hands over the sequence without its terminator.
      if type(seq) ~= 'string' or not seq:find('^\27%]7501;') then
        return
      end
      local terminator = ev.data.terminator or ST
      -- Agents (Claude Code) probe with `OSC 7501 ; ?` and report status only if
      -- answered. Nothing answers inside the :terminal, and forwarding the probe
      -- would land herdr's reply in Neovim's input. Answer it here instead.
      if seq:find('^\27%]7501;%?') then
        local chan = vim.bo[ev.buf].channel
        if chan and chan > 0 then
          vim.api.nvim_chan_send(chan, PROBE_REPLY .. terminator)
        end
        return
      end
      vim.b[ev.buf].herdr_7501 = true
      vim.api.nvim_ui_send(seq .. terminator)
    end,
  })

  vim.api.nvim_create_autocmd('TermClose', {
    group = group,
    desc = 'Clear the forwarded OSC 7501 status',
    callback = function(ev)
      if vim.b[ev.buf].herdr_7501 then
        vim.api.nvim_ui_send(CLEAR)
      end
    end,
  })
end

return M
