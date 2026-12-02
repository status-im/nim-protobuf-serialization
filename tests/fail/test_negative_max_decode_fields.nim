import ../../protobuf_serialization

type Invalid {.proto3, maxDecodeFields: -1.} = object
  value {.fieldNumber: 1, pint.}: int32

discard Protobuf.decode(@[byte 8, 1], Invalid)
