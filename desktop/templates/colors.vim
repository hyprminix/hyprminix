" Made by `hyprminix theme` from the theme's colors: a color scheme for Vim
" and Neovim.  ~/.vimrc and ~/.config/nvim/init.vim load it if hyprminix made
" them; from your own: source ~/.config/hyprminix/current/colors.vim
if has('termguicolors') | set termguicolors | endif
set background={{mode}}
highlight clear
if exists('syntax_on') | syntax reset | endif
let g:colors_name = 'hyprminix'
function! s:hi(group, fg, bg, ...)
  execute 'highlight' a:group 'guifg=' . a:fg 'guibg=' . a:bg
        \ 'gui=' . (a:0 ? a:1 : 'NONE') 'cterm=' . (a:0 ? a:1 : 'NONE')
endfunction
call s:hi('Normal', '{{foreground}}', '{{background}}')
call s:hi('NormalFloat', '{{foreground}}', '{{lighter_background}}')
call s:hi('LineNr', '{{muted}}', 'NONE')
call s:hi('CursorLineNr', '{{accent}}', 'NONE', 'bold')
call s:hi('CursorLine', 'NONE', '{{lighter_background}}')
call s:hi('ColorColumn', 'NONE', '{{lighter_background}}')
call s:hi('SignColumn', 'NONE', 'NONE')
call s:hi('EndOfBuffer', '{{muted}}', 'NONE')
call s:hi('NonText', '{{muted}}', 'NONE')
call s:hi('Folded', '{{dark_foreground}}', '{{lighter_background}}')
call s:hi('VertSplit', '{{muted}}', 'NONE')
call s:hi('WinSeparator', '{{muted}}', 'NONE')
call s:hi('StatusLine', '{{bright_foreground}}', '{{selection}}')
call s:hi('StatusLineNC', '{{dark_foreground}}', '{{lighter_background}}')
call s:hi('TabLine', '{{dark_foreground}}', '{{lighter_background}}')
call s:hi('TabLineSel', '{{background}}', '{{accent}}', 'bold')
call s:hi('TabLineFill', 'NONE', '{{lighter_background}}')
call s:hi('Visual', 'NONE', '{{selection}}')
call s:hi('Search', '{{background}}', '{{yellow}}')
call s:hi('IncSearch', '{{background}}', '{{orange}}')
call s:hi('MatchParen', '{{accent}}', '{{selection}}', 'bold')
call s:hi('Pmenu', '{{foreground}}', '{{lighter_background}}')
call s:hi('PmenuSel', '{{bright_foreground}}', '{{selection}}')
call s:hi('Directory', '{{blue}}', 'NONE')
call s:hi('Title', '{{accent}}', 'NONE', 'bold')
call s:hi('ErrorMsg', '{{red}}', 'NONE')
call s:hi('WarningMsg', '{{yellow}}', 'NONE')
call s:hi('ModeMsg', '{{accent}}', 'NONE')
call s:hi('MoreMsg', '{{green}}', 'NONE')
call s:hi('Question', '{{green}}', 'NONE')
" Vim shows italics in reverse where the terminal description lacks them.
call s:hi('Comment', '{{dark_foreground}}', 'NONE', has('nvim') ? 'italic' : 'NONE')
call s:hi('Constant', '{{orange}}', 'NONE')
call s:hi('String', '{{green}}', 'NONE')
call s:hi('Identifier', '{{foreground}}', 'NONE')
call s:hi('Function', '{{blue}}', 'NONE')
call s:hi('Statement', '{{magenta}}', 'NONE')
call s:hi('Operator', '{{cyan}}', 'NONE')
call s:hi('PreProc', '{{cyan}}', 'NONE')
call s:hi('Type', '{{yellow}}', 'NONE')
call s:hi('Special', '{{accent}}', 'NONE')
call s:hi('Underlined', '{{accent}}', 'NONE', 'underline')
call s:hi('Error', '{{red}}', 'NONE', 'bold')
call s:hi('Todo', '{{background}}', '{{yellow}}', 'bold')
call s:hi('DiffAdd', '{{green}}', '{{lighter_background}}')
call s:hi('DiffChange', '{{yellow}}', '{{lighter_background}}')
call s:hi('DiffDelete', '{{red}}', '{{lighter_background}}')
call s:hi('DiffText', '{{bright_foreground}}', '{{selection}}')
call s:hi('SpellBad', '{{red}}', 'NONE', 'underline')
call s:hi('DiagnosticError', '{{red}}', 'NONE')
call s:hi('DiagnosticWarn', '{{yellow}}', 'NONE')
call s:hi('DiagnosticInfo', '{{blue}}', 'NONE')
call s:hi('DiagnosticHint', '{{cyan}}', 'NONE')
delfunction s:hi
if has('nvim') | doautocmd ColorScheme hyprminix | endif

" Follow `hyprminix theme` in open editors: it sends SIGUSR1 to Neovim; Vim
" would not look for a signal before the next key, it looks at this file.
let g:hyprminix_colors = expand('<sfile>:p')
let g:hyprminix_time = getftime(g:hyprminix_colors)
if !exists('g:hyprminix_follow')
  let g:hyprminix_follow = 1
  if exists('##Signal')
    autocmd Signal SIGUSR1 execute 'source' fnameescape(g:hyprminix_colors) | redraw!
  elseif has('timers')
    function! HyprminixFollow(timer)
      let l:time = getftime(g:hyprminix_colors)
      if l:time != g:hyprminix_time && l:time >= 0 && l:time < localtime()
        execute 'source' fnameescape(g:hyprminix_colors)
        redraw!
      endif
    endfunction
    call timer_start(2000, 'HyprminixFollow', {'repeat': -1})
  endif
endif
