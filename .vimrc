" =============================================================================
" .vimrc — used purely as a SKK Japanese-input pad these days. Coding lives
" in Neovim (~/.config/nvim). When Vim launches (Cmd+J hotkey window, git
" commit, etc.) only the IME scratch buffer opens in hira mode.
"
" Plugins (denops.vim, skkeleton, vim-hybrid) live under ~/.vim/pack/plugins/
" start/ and are loaded by Vim's native :h packages mechanism. install.sh
" clones them.
" =============================================================================

" Some launch paths (e.g. `vim -u ~/.vimrc`, sourced by another vimrc) don't
" auto-enable nocompatible, which breaks line-continuation `\` and several
" plugin macros. Force it on.
set nocompatible

" Enable syntax highlighting and filetype-aware indent/plugins. Without
" `syntax enable`, custom `:syntax match` rules silently do nothing.
syntax enable
filetype plugin indent on

" Truecolor: iTerm2 advertises COLORTERM=truecolor even when $TERM is set to
" something conservative like screen-256color (e.g. when tmux is the parent
" and exports it down). Without these escape sequences and termguicolors,
" all the kanagawa hex colors silently round to the nearest 256-color
" approximation and our highlights look washed out / identical.
" Windows Terminal doesn't set COLORTERM when it launches the pad directly
" (no login shell in between), but always exports WT_SESSION.
if $COLORTERM ==# 'truecolor' || $COLORTERM ==# '24bit' || exists('$WT_SESSION')
  let &t_8f = "\<Esc>[38;2;%lu;%lu;%lum"
  let &t_8b = "\<Esc>[48;2;%lu;%lu;%lum"
  set termguicolors
endif

let s:scratch_file = expand('~/Documents/ime-scratch')
let s:skk_dict     = expand('~/.skk/SKK-JISYO.L')
let s:commit_url   = 'hammerspoon://nvim-ime-commit'
let s:commit_reg   = has('clipboard') ? '+' : '"'
" On WSL there is no Hammerspoon to call; the committed text is left in this
" file for windows/vim-ime.ahk (AutoHotkey), which pastes it on the Windows
" side.
let s:handoff_file = expand('~/.cache/vim-ime/commit')
let s:is_wsl       = exists('$WSL_DISTRO_NAME')
" On WSL the hand-off goes through a file, so the register is only an
" internal buffer. A +clipboard build with no working provider makes
" setreg('+') a silent no-op while getreg('+') returns stale data
" persisted in viminfo, so always use the unnamed register here.
" (On macOS the Hammerspoon hand-off still needs the '+' register.)
if s:is_wsl
  let s:commit_reg = '"'
endif
let s:skkeleton_ready = 0

" iTerm2's hotkey window may launch Vim via `bash -c`, which bypasses .zshrc
" / .bashrc, so $PATH only contains the system defaults. denops needs `deno`
" in $PATH; explicitly add the locations it can live in.
let $PATH = $HOME . '/.local/bin:/opt/homebrew/bin:' . $HOME . '/.deno/bin:' . $PATH

" -----------------------------------------------------------------------------
" Minimal UI / behaviour.
" -----------------------------------------------------------------------------
set number
set norelativenumber
set signcolumn=no
set laststatus=2
set cmdheight=1
set noruler
" The mode indicator goes into the statusline below; no need to also have
" Vim print "-- INSERT --" in the command line area.
set noshowmode
set noshowcmd
" Builds without clipboard support (-clipboard) simply skip this.
if has('clipboard')
  set clipboard=unnamedplus
endif
set noswapfile
set nobackup
set nowritebackup
set encoding=utf-8

" Snappy mode switching: in a terminal, <Esc> is the prefix of escape codes
" for arrow keys, function keys, etc., so Vim waits 'ttimeoutlen' before
" treating a lone <Esc> as ESC. Default is -1 (== timeoutlen, 1000ms),
" which makes leaving insert mode feel like pressing through molasses.
" 5ms is fine for a local iTerm2 hotkey window — escape sequences arrive
" within microseconds when the terminal lives on the same machine.
set ttimeout
set ttimeoutlen=5

" Disable <C-c> in insert / cmdline modes so it stops standing in for <Esc>.
" Vim's default behaviour treats <C-c> like a weak Esc; map it to <Nop> to
" force ourselves to actually use <Esc> (or <C-[>).
inoremap <C-c> <Nop>
cnoremap <C-c> <Nop>

" Colorscheme. termguicolors is set above when COLORTERM is truecolor.
set background=dark
" azumakuniyuki/vim-colorschemes — Japanese-traditional-color themes.
" Try: heiankyo / michitsuna / mikeneko / nebuchadnezzar / russian-blue /
" sabineko / shironeko / soba / tatami
silent! colorscheme sabineko

" -----------------------------------------------------------------------------
" Statusline: only show what's actually useful for an IME pad, and colour each
" piece using the kanagawa palette so it's pleasant to glance at.
"   center: SKK mode  ([hira] green / [kata] violet / [off] gray)
"   right : current line's char count (yellow) · clock (blue)
" -----------------------------------------------------------------------------

" Status segments. To keep redraws fast we read pre-computed string vars
" instead of calling functions on every redraw. The mode label and color
" are updated by ModeChanged below; SKK mode by skkeleton's User events.
function! StatusMode() abort
  return get(g:, 'vim_ime_mode_label', '  普 ')
endfunction

function! StatusSkk() abort
  return get(g:, 'vim_ime_skk_mode', ' 󰊠 英 ')
endfunction

function! StatusCharCount() abort
  return '  字 ' . strchars(getline('.')) . ' '
endfunction

" Powerline-style statusline. Layout:
"
"    普   󰊠 あ    字 42                       󰥔 22:05
"   ╰mode╯╰────skk───╯╰─chars─╯       ╰──clock──╯
"
" Each chip has its own bg color and the powerline arrow between two
" chips uses the previous chip's bg as fg, so the arrow appears to flow
" from one chip into the next. Requires a Nerd Font (provided by
" JetBrainsMono Nerd Font in the "Japanese Input" iTerm2 profile).
let g:vim_ime_sep_right = ''   " powerline arrow pointing right
let g:vim_ime_sep_left  = ''   " powerline arrow pointing left
let g:vim_ime_clock_icon = '󰥔'

set statusline=%#StatusLine#%{StatusMode()}
set statusline+=%#StatusSep1#%{g:vim_ime_sep_right}
set statusline+=%#StatusSkkChip#%{StatusSkk()}
set statusline+=%#StatusSep2#%{g:vim_ime_sep_right}
set statusline+=%#StatusCharsChip#%{StatusCharCount()}
set statusline+=%#StatusSep3#%{g:vim_ime_sep_right}
set statusline+=%#StatusFill#\ %=
set statusline+=%#StatusSep4#%{g:vim_ime_sep_left}
set statusline+=%#StatusClock#\ %{g:vim_ime_clock_icon}\ %{strftime('%H:%M')}\ %*

" Update the cached SKK mode whenever skkeleton tells us about a state
" change. This avoids calling skkeleton functions from the statusline
" expression on every cursor movement.
function! s:refresh_skk_mode() abort
  let l:enabled = exists('g:loaded_skkeleton') && skkeleton#is_enabled()
  let l:mode = l:enabled ? skkeleton#mode() : ''
  let g:vim_ime_skk_mode = vim_ime#skk_label(l:enabled, l:mode)
endfunction

augroup vim_ime_skk_mode_cache
  autocmd!
  autocmd User skkeleton-mode-changed call s:refresh_skk_mode()
  autocmd User skkeleton-enable-pre   call s:refresh_skk_mode()
  autocmd User skkeleton-enable-post  call s:refresh_skk_mode()
  autocmd User skkeleton-disable-pre  call s:refresh_skk_mode()
  autocmd User skkeleton-disable-post call s:refresh_skk_mode()
  autocmd VimEnter                    * let g:vim_ime_skk_mode = ' 英 '
augroup END

" Update both the mode label string and the StatusLine highlight on every
" mode change. Reading a pre-computed string in the statusline is much
" cheaper than calling mode() inside %{...}.
" The pure mapping (mode -> {label, hl}) lives in autoload/vim_ime.vim
" so it can be unit-tested.
function! s:refresh_mode() abort
  let l:info = vim_ime#mode_label(mode())
  let g:vim_ime_mode_label = l:info.label
  execute 'highlight! link StatusLine ' . l:info.hl
endfunction

augroup vim_ime_mode_refresh
  autocmd!
  autocmd ModeChanged * call s:refresh_mode() | call s:refresh_sep1_color()
  autocmd VimEnter    * call s:refresh_mode() | call s:refresh_sep1_color()
augroup END


" Highlight groups (kanagawa wave palette).
" Statusline background is the same as the editor background (#1F1F28 sumiInk3)
" so the bar blends in instead of looking like a separate plate. Mode pills
" use the dark background as foreground so the colored chip really pops.
function! s:apply_status_highlights() abort
  " Sabineko palette. Each chip has its own bg, and the powerline arrow
  " between two chips uses the previous chip's bg as its fg so the arrow
  " visually flows from one section into the next.
  "
  " Chip palette (warm tones only, no blue/violet):
  "   mode  : 山吹橙 / 桜 / 真紅 / 鮮橙 / 山吹黄  (per-mode)
  "   skk   : 焦茶 (#3f312b) bg + 生成り fg
  "   chars : 古茶 (#583822) bg + 山吹黄 fg
  "   clock : 焦茶 bg + 灰 fg
  let l:editor_bg = '#16160e'
  let l:skk_bg    = '#3f312b'  " 焦茶
  let l:chars_bg  = '#583822'  " 古茶
  let l:clock_bg  = '#3f312b'

  " Mode chips (left).
  highlight! StatusModeN guifg=#16160e guibg=#f39800 gui=bold
  highlight! StatusModeI guifg=#16160e guibg=#f4b3c2 gui=bold
  highlight! StatusModeV guifg=#ede4cd guibg=#e2041b gui=bold
  highlight! StatusModeR guifg=#16160e guibg=#eb6101 gui=bold
  highlight! StatusModeC guifg=#16160e guibg=#f7c114 gui=bold

  " Right-side chips.
  execute 'highlight! StatusSkkChip guifg=#ede4cd guibg=' . l:skk_bg . ' gui=bold'
  execute 'highlight! StatusCharsChip guifg=#f7c114 guibg=' . l:chars_bg
  execute 'highlight! StatusClock guifg=#afafb0 guibg=' . l:clock_bg

  " Filler in the middle uses the editor background.
  execute 'highlight! StatusFill guifg=#ede4cd guibg=' . l:editor_bg

  " Separators. Each arrow's fg = previous chip's bg, bg = next chip's bg.
  "   sep1: mode    -> skk    (fg follows mode color, set in refresh_sep1_color)
  "   sep2: skk     -> chars
  "   sep3: chars   -> fill (editor bg)
  "   sep4: fill    -> clock
  execute 'highlight! StatusSep2 guifg=' . l:skk_bg   . ' guibg=' . l:chars_bg
  execute 'highlight! StatusSep3 guifg=' . l:chars_bg . ' guibg=' . l:editor_bg
  execute 'highlight! StatusSep4 guifg=' . l:clock_bg . ' guibg=' . l:editor_bg

  " StatusLine itself starts as the normal-mode chip.
  highlight! link StatusLine StatusModeN
  execute 'highlight! StatusLineNC guifg=#595857 guibg=' . l:editor_bg
    \ . ' gui=NONE cterm=NONE'
endfunction

" Sep1 needs its fg to track whichever color the current mode chip uses.
" Re-define on every mode change. The mode -> color mapping lives in
" autoload/vim_ime.vim.
function! s:refresh_sep1_color() abort
  let l:fg = vim_ime#mode_arrow_color(mode())
  execute 'highlight! StatusSep1 guifg=' . l:fg . ' guibg=#3f312b gui=bold'
endfunction

augroup vim_ime_status_colors
  autocmd!
  autocmd VimEnter,ColorScheme * call s:apply_status_highlights()
augroup END

" -----------------------------------------------------------------------------
" Japanese script highlighting + skkeleton conversion markers.
"
" Color tracks the writing system so the eye picks out hiragana / katakana /
" kanji at a glance, and makes SKK's conversion state visually obvious:
"   ▽xxxxx   pre-conversion kana being typed (carpYellow)
"   ▼xxxxx   active conversion choosing a candidate (surimiOrange)
"   *        okurigana marker inside ▽ blocks (autumnRed)
" -----------------------------------------------------------------------------
function! s:apply_japanese_syntax() abort
  " Skip when called outside a real buffer context (e.g. ColorScheme that
  " fires before VimEnter).
  if !exists('b:changedtick')
    return
  endif

  " Toplevel matches; SKK markers come first so they win against the
  " bare kana matches that follow.
  syntax match JpSkkPre   /▽[^▼\n]*/
  syntax match JpSkkConv  /▼[^\n]*/
  syntax match JpSkkOkuri /\*/    contained containedin=JpSkkPre

  syntax match JpHiragana /[ぁ-ゖ゛-ゟ]\+/
  syntax match JpKatakana /[゠-ヿ]\+/
  syntax match JpKanji    /[一-龯々]\+/

  " Sabineko (rusty cat) palette — all warm tones, no blue/violet.
  "   ひらがな: 生成り (kinari, off-white) — 主役、最も読みやすい
  "   カタカナ: 桜色 (sakura, soft pink) — 外来語、柔らかく
  "   漢字    : 山吹橙 (yamabuki orange) — 強調、暖色
  "   ▽       : 山吹黄 (yellow) — 確定前、進行中
  "   ▼       : 鮮やかオレンジ — 変換候補、選択中
  "   *       : 真紅 — 送り仮名マーカー、警告色
  highlight! JpHiragana guifg=#ede4cd
  highlight! JpKatakana guifg=#f4b3c2
  highlight! JpKanji    guifg=#f39800
  highlight! JpSkkPre   guifg=#f7c114 gui=italic
  highlight! JpSkkConv  guifg=#eb6101 gui=bold
  highlight! JpSkkOkuri guifg=#e2041b gui=bold

endfunction

" Highlights only — re-applied when the colorscheme changes so kanagawa
" can't accidentally clobber them. The actual :syntax match commands run
" inside open_scratch_at_bottom() once the scratch buffer is loaded.
augroup vim_ime_japanese_syntax
  autocmd!
  autocmd ColorScheme * call s:apply_japanese_syntax()
augroup END

" -----------------------------------------------------------------------------
" Plugin configuration.
" -----------------------------------------------------------------------------
augroup vim_ime_skkeleton
  autocmd!
  autocmd User skkeleton-initialize-pre call s:skkeleton_init()
augroup END

function! s:skkeleton_init() abort
  call skkeleton#config({'globalDictionaries': [[s:skk_dict, 'euc-jp']]})
endfunction

" enable (not toggle): pressing <C-j> always lands in hira regardless of
" current state. Disable by leaving insert mode (<Esc>).
imap <C-j> <Plug>(skkeleton-enable)
cmap <C-j> <Plug>(skkeleton-enable)

" The pad is Japanese-first: re-entering insert mode in the scratch buffer
" lands in hiragana again. Esc disables skkeleton and `i` alone used to
" leave it off, which trapped English input with no obvious way back.
augroup vim_ime_skk_insert_enter
  autocmd!
  autocmd InsertEnter * call s:enter_hira()
augroup END

" -----------------------------------------------------------------------------
" Helpers.
" -----------------------------------------------------------------------------
function! s:is_scratch() abort
  return expand('%:p') ==# s:scratch_file
endfunction

function! s:configure_scratch() abort
  if s:is_scratch()
    let &titlestring = 'vim-ime-pad'
    set title
    nnoremap <silent> <buffer> <CR> :call <SID>commit_line()<CR>
    xnoremap <silent> <buffer> <CR> :<C-u>call <SID>commit_selection()<CR>
    let b:vim_ime_scratch = 1
  elseif get(b:, 'vim_ime_scratch', 0)
    nunmap <buffer> <CR>
    xunmap <buffer> <CR>
    unlet b:vim_ime_scratch
  endif
endfunction

function! s:ensure_trailing_blank_line() abort
  if vim_ime#needs_trailing_blank(getline(1, '$'))
    call append(line('$'), '')
  endif
endfunction

function! s:open_scratch_at_bottom() abort
  call mkdir(fnamemodify(s:scratch_file, ':h'), 'p')
  if !filereadable(s:scratch_file)
    call writefile([], s:scratch_file)
  endif
  execute 'edit ' . fnameescape(s:scratch_file)
  " Force a non-empty filetype so the syntax engine actually loads in this
  " buffer; without it our :syntax match commands silently noop. text.vim
  " is tiny and harmless for our use.
  setlocal filetype=text
  call s:apply_japanese_syntax()
  call s:ensure_trailing_blank_line()
  normal! G$
  startinsert!
  call s:enter_hira()
endfunction

function! s:enter_hira() abort
  if !s:is_scratch() || !s:skkeleton_ready
    return
  endif
  if mode() !~# 'i'
    startinsert!
  endif
  call skkeleton#handle('enable', {})
endfunction

function! s:commit() abort
  silent write
  if s:is_wsl
    call vim_ime#write_handoff(s:handoff_file, getreg(s:commit_reg))
    " Resident on WSL: the AutoHotkey watcher pastes the text and tucks
    " the window away, so stay alive and leave a fresh line ready at the
    " bottom. Quitting here would force a cold start on the next open.
    call s:prepare_next_line()
    return
  endif
  " Resident on macOS too: prepare the next line before Hammerspoon moves
  " focus to the paste target. The iTerm2 hotkey window auto-hides then,
  " while Vim and skkeleton stay warm for the next Cmd+J.
  call s:prepare_next_line()
  call system('open -g ' . shellescape(s:commit_url))
  if v:shell_error
    throw 'vim-ime: failed to hand off to Hammerspoon'
  endif
endfunction

function! s:prepare_next_line() abort
  call s:ensure_trailing_blank_line()
  silent write
  normal! G$
  startinsert!
  call s:enter_hira()
endfunction

function! s:autosave() abort
  if s:is_scratch() && &modified && &buftype ==# ''
    silent write
  endif
endfunction

" -----------------------------------------------------------------------------
" Startup: only auto-open the scratch file when Vim is launched with no
" arguments (i.e. plain `vim` or the iTerm2 hotkey window). When invoked
" with an ordinary file (e.g. `vim foo.md`, git's COMMIT_EDITMSG), leave
" its input mode and save/quit behaviour alone.
" -----------------------------------------------------------------------------
augroup vim_ime_startup
  autocmd!
  autocmd BufEnter,BufFilePost * call s:configure_scratch()
  autocmd VimEnter * if argc() == 0 | call s:open_scratch_at_bottom() | endif
  autocmd VimEnter * call s:configure_scratch() | call s:enter_hira()
  autocmd User DenopsPluginPost:skkeleton let s:skkeleton_ready = 1 | call s:enter_hira()
augroup END

" -----------------------------------------------------------------------------
" Commit (normal/visual <CR>): yank current line / selection without trailing
" newline, hand off to Hammerspoon (macOS) or the AutoHotkey script (WSL).
" The pad stays resident on both platforms, so the next Cmd+J or
" Win+J / Muhenkan+J reopens without waiting for skkeleton to start.
"
" Only enabled when editing the scratch file, otherwise <CR> behaves
" normally (so it doesn't break git commit messages, etc.).
" -----------------------------------------------------------------------------
function! s:commit_line() abort
  if !s:is_scratch()
    throw 'vim-ime: only the scratch buffer can be sent'
  endif
  call setreg(s:commit_reg, getline('.'))
  call s:commit()
endfunction

function! s:commit_selection() abort
  if !s:is_scratch()
    throw 'vim-ime: only the scratch buffer can be sent'
  endif
  execute 'silent normal! gv"' . s:commit_reg . 'y'
  call setreg(s:commit_reg, substitute(getreg(s:commit_reg), '\n$', '', ''))
  call s:commit()
endfunction

" -----------------------------------------------------------------------------
" Auto-save only the scratch buffer.
" -----------------------------------------------------------------------------
augroup vim_ime_autosave
  autocmd!
  autocmd InsertLeave,TextChanged,FocusLost * call s:autosave()
augroup END
