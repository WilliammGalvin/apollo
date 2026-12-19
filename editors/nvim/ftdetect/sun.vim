" Sun filetype detection (mirrors docs/sun-language.md).
augroup SunFtdetect
  autocmd!
  autocmd BufNewFile,BufRead *.sun setfiletype sun
augroup END
