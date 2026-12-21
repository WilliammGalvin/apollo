" Vim syntax file for Sun (Apollo scene runner).
" Mirrors the token table in docs/sun-language.md.
if exists("b:current_syntax")
  finish
endif

" Keywords are case-insensitive (spec Q3).
syn case ignore

" Punctuation: [ ] , = :
syn match sunPunctuation "[][=,:]"

" Identifiers: device, colour, and group names.
syn match sunIdentifier "\<[A-Za-z0-9_.\-]\+"

" Integers, then durations (more specific, defined later so it wins
" at the same start position; the unit is a contained match).
syn match sunNumber "\<[0-9]\+\>"
syn match sunDurationUnit contained "\%(ms\|s\|m\)\>"
syn match sunDuration "[0-9]\+\%(ms\|s\|m\)\>" contains=sunDurationUnit

" Command and control keywords.
syn keyword sunControl start loop parallel
syn keyword sunCommand on off brightness hsv temp wait log
syn keyword sunDeviceOption using address id port settle
syn keyword sunRgb rgb
syn keyword sunInf inf

" Loop counts: the integer/inf in `loop <n>:` / `loop inf:` is covered by
" sunNumber/sunInf above; the colon is sunPunctuation.

" Directives: @device, @color, @group.
syn match sunDirective "@\%(device\|color\|group\)\>"

" Strings (double-quoted).
syn region sunString start=+"+ skip=+\\"+ end=+"+ oneline

" Comments: % to end of line. Defined last so % wins at its position.
syn match sunComment "%.*"

hi def link sunComment Comment
hi def link sunString String
hi def link sunDirective PreProc
hi def link sunControl Statement
hi def link sunCommand Keyword
hi def link sunDeviceOption Keyword
hi def link sunRgb Type
hi def link sunInf Constant
hi def link sunDuration Number
hi def link sunNumber Number
hi def link sunDurationUnit Constant
hi def link sunIdentifier Identifier
hi def link sunPunctuation Punctuation

let b:current_syntax = "sun"
