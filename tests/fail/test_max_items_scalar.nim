import ../../protobuf_serialization

type Invalid {.proto3.} = object
  value {.fieldNumber: 1, pint, maxItems: 1.}: int32

discard Protobuf.decode(@[byte 8, 1], Invalid)
