import ../../protobuf_serialization

type Invalid {.proto3.} = object
  values {.fieldNumber: 1, pint, maxItems: -1.}: seq[int32]

discard Protobuf.decode(@[byte 8, 1], Invalid)
