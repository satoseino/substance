" ----------------------------------------------------------------------------
" Autocommands
" ----------------------------------------------------------------------------
" Set extension name for Bash scripts

augroup ShellScriptFileType
  autocmd!
  autocmd BufRead,BufNewFile *.sh,*.bashrc let b:is_bash = 1 | set filetype=bash
augroup END
" ----------------------------------------------------------------------------
" For Markdown files, show rendered HTML in browser

function! s:SetupMarkdownMappings()
  nnoremap <buffer> <silent> \ll :call <SID>RenderMarkdownFile()<CR>
endfunction

function! s:RenderMarkdownFile()
  let l:curr_file = expand('%:p')

  call system('toolkit-show-md ' . shellescape(l:curr_file) . ' >/dev/null 2>&1')
endfunction

augroup MarkdownShowFile
  autocmd!
  autocmd FileType markdown call s:SetupMarkdownMappings()
augroup END
" ----------------------------------------------------------------------------
" For Claude Code prompts (Ctrl+G), fill in the /compact prompt used after writing specs, then save and quit.
" Replaces line 1, since a slash command must be at the very start of the prompt.

augroup ClaudePromptMappings
  autocmd!
  autocmd BufRead,BufNewFile claude-prompt-*.md nnoremap <buffer> \cs :call setline(1, '/compact Focus on the spec file(s) just written. We will review them after the /compact run.')<CR>:wq<CR>
augroup END
" ----------------------------------------------------------------------------
