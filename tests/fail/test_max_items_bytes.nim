import ../../protobuf_serialization

type Invalid {.proto3.} = object
  value {.fieldNumber: 1, maxItems: 1.}: seq[byte]

discard Protobuf.decode(@[byte 10, 1, 0], Invalid)
