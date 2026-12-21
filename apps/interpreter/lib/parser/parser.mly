%{
    open Ast

    type declaration =
      | DeviceDecl of device
      | ColourDecl of colour
      | GroupDecl of group

    let furthest_pos (a : Lexing.position) (b : Lexing.position) =
      if (b.pos_lnum, b.pos_cnum) > (a.pos_lnum, a.pos_cnum) then b else a
%}

%token AT DEVICE COLOR GROUP LBRACKET RBRACKET COMMA COLON EQ
%token START LOOP PARALLEL INF RGB LOG WAIT ON OFF
%token BRIGHTNESS HSV TEMP
%token USING ADDRESS ID PORT SETTLE
%token <string> IDENT STRING
%token <int> INT DURATION
%token NEWLINE INDENT DEDENT
%token EOF

%start <Ast.program> program

%%

program:
    | separators decls = list(declaration)
        kw = START COLON NEWLINE INDENT body = block DEDENT EOF
        { let devices, colours, groups =
            List.fold_left
              (fun (devices, colours, groups) -> function
                | DeviceDecl d -> (d :: devices, colours, groups)
                | ColourDecl c -> (devices, c :: colours, groups)
                | GroupDecl g -> (devices, colours, g :: groups))
              ([], [], []) decls
          in
          { devices = List.rev devices;
            colours = List.rev colours;
            groups = List.rev groups;
            main = body;
            range = range_of_positions $startpos(kw) $endpos(body) } }

separators:
    | list(NEWLINE) { () }

eol:
    | NEWLINE+ { () }

declaration:
    | d = device { d }
    | c = colour { c }
    | g = group { g }

device:
    | at = AT DEVICE name = IDENT eol
        { DeviceDecl
            { name;
              name_range = range_of_positions $startpos(name) $endpos(name);
              ref_ = Registered name;
              driver_range = None;
              settle_ms = None;
              range = range_of_positions $startpos(at) $endpos(name) } }
    | at = AT DEVICE name = IDENT USING conn = STRING
        addr = inline_endpoint
        port = inline_port
        settle = inline_settle
        eol
        { DeviceDecl
            { name;
              name_range = range_of_positions $startpos(name) $endpos(name);
              ref_ = Inline { driver = conn; endpoint = addr; port };
              driver_range =
                Some (range_of_positions $startpos(conn) $endpos(conn));
              settle_ms = settle;
              range =
                range_of_positions $startpos(at)
                  (furthest_pos $endpos(conn)
                     (furthest_pos $endpos(addr)
                        (furthest_pos $endpos(port) $endpos(settle)))) } }

inline_endpoint:
    | ADDRESS a = STRING { Some (Address a) }
    | ID i = STRING { Some (Id i) }
    | { None }

inline_port:
    | PORT p = INT { Some p }
    | { None }

inline_settle:
    | SETTLE d = DURATION { Some d }
    | { None }

colour:
    | at = AT COLOR name = IDENT EQ RGB
        r = INT g = INT b = INT eol
        { ColourDecl
            { name;
              name_range = range_of_positions $startpos(name) $endpos(name);
              r;
              r_range = range_of_positions $startpos(r) $endpos(r);
              g;
              g_range = range_of_positions $startpos(g) $endpos(g);
              b;
              b_range = range_of_positions $startpos(b) $endpos(b);
              range = range_of_positions $startpos(at) $endpos(b) } }

group:
    | at = AT GROUP name = IDENT EQ lb = LBRACKET
        members = separated_nonempty_list(COMMA, group_member)
        rb = RBRACKET eol
        { GroupDecl
            { name;
              name_range = range_of_positions $startpos(name) $endpos(name);
              members;
              range = range_of_positions $startpos(at) $endpos(rb) } }

group_member:
    | name = IDENT
        { (name, range_of_positions $startpos(name) $endpos(name)) }

block:
    | stmts = separated_nonempty_list(sep, stmt) { stmts }

sep:
    | NEWLINE+ { () }

loop_count:
    | n = INT { Some (n, range_of_positions $startpos(n) $endpos(n)) }
    | INF { None }

stmt:
  | LOG s = STRING { Log (s, range_of_positions $startpos(s) $endpos(s)) }
  | WAIT d = DURATION { Wait (d, range_of_positions $startpos(d) $endpos(d)) }
  | kw = LOOP count = loop_count COLON NEWLINE INDENT body = block DEDENT
      { Loop (count, body, range_of_positions $startpos(kw) $endpos(count)) }
  | kw = PARALLEL COLON NEWLINE INDENT body = block DEDENT
      { Parallel (body, range_of_positions $startpos(kw) $endpos(kw)) }
  | name = IDENT ON { DeviceOn { name; range = range_of_positions $startpos(name) $endpos(name) } }
  | name = IDENT OFF { DeviceOff { name; range = range_of_positions $startpos(name) $endpos(name) } }
  | name = IDENT BRIGHTNESS v = INT { DeviceBrightness ({ name; range = range_of_positions $startpos(name) $endpos(name) }, (v, range_of_positions $startpos(v) $endpos(v))) }
  | name = IDENT HSV c = IDENT { DeviceHsv ({ name; range = range_of_positions $startpos(name) $endpos(name) }, HsvNamed { name = c; range = range_of_positions $startpos(c) $endpos(c) }) }
  | name = IDENT HSV h = INT s = INT v = INT { DeviceHsv ({ name; range = range_of_positions $startpos(name) $endpos(name) }, HsvNumeric { h = (h, range_of_positions $startpos(h) $endpos(h)); s = (s, range_of_positions $startpos(s) $endpos(s)); v = (v, range_of_positions $startpos(v) $endpos(v)) }) }
  | name = IDENT TEMP t = INT { DeviceTemp ({ name; range = range_of_positions $startpos(name) $endpos(name) }, (t, range_of_positions $startpos(t) $endpos(t))) }

%%
