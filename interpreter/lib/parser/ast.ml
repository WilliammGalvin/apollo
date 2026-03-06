type device = {
  name : string;
  host : string;
  port : int;
  connector : string;
} [@@deriving show]

type expr =
  | Log of string
  | Wait of int
  | DeviceOn of string
  | DeviceOff of string
  | DeviceBrightness of string * int
  | DeviceHsv of string * int * int * int
  | DeviceTemp of string * int
  [@@deriving show]

type block = expr list [@@deriving show]

type program = {
  devices : device list;
  main : block;
} [@@deriving show]