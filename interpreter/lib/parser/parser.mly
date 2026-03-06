%{
    open Ast
%}

%token HASH DEVICE LBRACKET RBRACKET COMMA COLON
%token LOG WAIT ON OFF MAIN
%token BRIGHTNESS HSV TEMP
%token <string> IDENT STRING
%token <int> INT DURATION
%token NEWLINE INDENT DEDENT
%token EOF

%start <Ast.program> program

%%

program:
    | separators devices = list(device) MAIN COLON NEWLINE INDENT body = block DEDENT EOF
        { { devices; main = body } }

separators:
    | list(NEWLINE) { () }

device:
    | HASH DEVICE name = IDENT
        LBRACKET host = STRING COMMA port = INT COMMA conn = STRING RBRACKET separators
        { { name; host; port; connector = conn } }

block:
    | stmts = separated_nonempty_list(sep, stmt) { stmts }

sep:
    | NEWLINE+ { () }

stmt:
  | LOG s = STRING { Log s }
  | WAIT d = DURATION { Wait d }
  | name = IDENT ON { DeviceOn name }
  | name = IDENT OFF { DeviceOff name }
  | name = IDENT BRIGHTNESS v = INT { DeviceBrightness (name, v) }
  | name = IDENT HSV h = INT s = INT v = INT { DeviceHsv (name, h, s, v) }
  | name = IDENT TEMP t = INT { DeviceTemp (name, t) }
