open Ctypes
open Foreign

let lib = Dl.dlopen ~filename:"libapollo.so" ~flags:[ Dl.RTLD_NOW ]

type connector_struct

let connector_t : connector_struct structure typ =
  structure "apollo_connector"

type light_struct

let light_t : light_struct structure typ = structure "apollo_light"
let _host = field light_t "host" (array 64 char)
let _port = field light_t "port" int
let _conn = field light_t "connector" (ptr connector_t)
let () = seal light_t

type connector = connector_struct structure ptr
type t = light_struct structure ptr

let apollo_create_connector =
  foreign ~from:lib "apollo_create_connector"
    (string @-> returning (ptr connector_t))

let apollo_light_init =
  foreign ~from:lib "apollo_light_init"
    (ptr light_t @-> string @-> int @-> ptr connector_t @-> returning int)

let apollo_light_on =
  foreign ~from:lib "apollo_light_on" (ptr light_t @-> returning int)

let apollo_light_off =
  foreign ~from:lib "apollo_light_off" (ptr light_t @-> returning int)

let apollo_light_hsv =
  foreign ~from:lib "apollo_light_hsv"
    (ptr light_t @-> int @-> int @-> int @-> returning int)

let apollo_light_brightness =
  foreign ~from:lib "apollo_light_brightness"
    (ptr light_t @-> int @-> returning int)

let apollo_light_color_temp =
  foreign ~from:lib "apollo_light_color_temp"
    (ptr light_t @-> int @-> returning int)

let status_name = function
  | 0 -> "APOLLO_OK"
  | -1 -> "APOLLO_ERR_CONNECT"
  | -2 -> "APOLLO_ERR_SEND"
  | -3 -> "APOLLO_ERR_TIMEOUT"
  | _ -> "unknown status"

let check_status symbol status =
  if status = 0 then Ok ()
  else
    Error
      (Printf.sprintf "%s failed: %s (%d)" symbol (status_name status)
         status)

let create_connector name =
  let connector = apollo_create_connector name in
  if is_null connector then
    Error
      (Printf.sprintf
         "apollo_create_connector failed: unknown connector '%s' (NULL)"
         name)
  else Ok connector

let init ~host ~port connector =
  let bulb = allocate_n light_t ~count:1 in
  let result =
    check_status "apollo_light_init"
      (apollo_light_init bulb host port connector)
  in
  Result.map (fun () -> bulb) result

let on light =
  check_status "apollo_light_on" (apollo_light_on light)

let off light =
  check_status "apollo_light_off" (apollo_light_off light)

let brightness light v =
  check_status "apollo_light_brightness"
    (apollo_light_brightness light v)

let hsv light h s v =
  check_status "apollo_light_hsv" (apollo_light_hsv light h s v)

let color_temp light temp =
  check_status "apollo_light_color_temp"
    (apollo_light_color_temp light temp)
