open Sun_lexer
open Sun_eval

let () =
  let file = "scripts/main.sun" in
  let src = In_channel.with_open_text file In_channel.input_all in
  let next_token = Sun_lexer.Lexer.tokenize src in
  let program =
    MenhirLib.Convert.Simplified.traditional2revised Sun_parser.Parser.program
      next_token
  in
  Eval.eval_program program
