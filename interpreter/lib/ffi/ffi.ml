open Ctypes
open Foreign

let lib = Dl.dlopen ~filename:"libapollo.so" ~flags:[ Dl.RTLD_NOW ]

type connector

let connector_t : connector structure typ = structure "apollo_connector"

type light

let light_t : light structure typ = structure "apollo_light"
let _host = field light_t "host" (array 64 char)
let _port = field light_t "port" int
let _conn = field light_t "connector" (ptr connector_t)
let () = seal light_t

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
