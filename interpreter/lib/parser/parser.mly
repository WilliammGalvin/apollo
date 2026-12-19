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
    | separators devices = list(device) main_kw = MAIN COLON NEWLINE INDENT body = block DEDENT EOF
        { { devices; colours = []; groups = []; main = body;
            range = range_of_positions $startpos(main_kw) $endpos(body) } }

separators:
    | list(NEWLINE) { () }

device:
    | hash = HASH DEVICE name = IDENT
        lb = LBRACKET host = STRING COMMA port = INT COMMA conn = STRING rb = RBRACKET separators
        { { name;
            name_range = range_of_positions $startpos(name) $endpos(name);
            host;
            host_range = range_of_positions $startpos(host) $endpos(host);
            port;
            port_range = range_of_positions $startpos(port) $endpos(port);
            connector = conn;
            connector_range = range_of_positions $startpos(conn) $endpos(conn);
            range = range_of_positions $startpos(hash) $endpos(rb) } }

block:
    | stmts = separated_nonempty_list(sep, stmt) { stmts }

sep:
    | NEWLINE+ { () }

stmt:
  | LOG s = STRING { Log (s, range_of_positions $startpos(s) $endpos(s)) }
  | WAIT d = DURATION { Wait (d, range_of_positions $startpos(d) $endpos(d)) }
  | name = IDENT ON { DeviceOn { name; range = range_of_positions $startpos(name) $endpos(name) } }
  | name = IDENT OFF { DeviceOff { name; range = range_of_positions $startpos(name) $endpos(name) } }
  | name = IDENT BRIGHTNESS v = INT { DeviceBrightness ({ name; range = range_of_positions $startpos(name) $endpos(name) }, (v, range_of_positions $startpos(v) $endpos(v))) }
  | name = IDENT HSV h = INT s = INT v = INT { DeviceHsv ({ name; range = range_of_positions $startpos(name) $endpos(name) }, HsvNumeric { h = (h, range_of_positions $startpos(h) $endpos(h)); s = (s, range_of_positions $startpos(s) $endpos(s)); v = (v, range_of_positions $startpos(v) $endpos(v)) }) }
  | name = IDENT TEMP t = INT { DeviceTemp ({ name; range = range_of_positions $startpos(name) $endpos(name) }, (t, range_of_positions $startpos(t) $endpos(t))) }
