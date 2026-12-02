# Run with: nim c -d:release -r tests/benchmark_decode.nim
import std/[times, strutils]
import ../protobuf_serialization

type
  Scalar {.proto3.} = object
    value {.fieldNumber: 1, pint.}: int32
  Packed {.proto3.} = object
    values {.fieldNumber: 1, pint.}: seq[int32]
  Entry {.proto3.} = object
    id {.fieldNumber: 1, pint.}: int32
    payload {.fieldNumber: 2.}: seq[byte]
  Batch {.proto3.} = object
    entries {.fieldNumber: 1.}: seq[Entry]
  Envelope {.proto3.} = object
    batch {.fieldNumber: 1.}: Batch

template benchmark(name: string, input: untyped, count: int, measure: untyped) =
  block:
    let encoded = Protobuf.encode(input)
    var checksum = 0
    # Warm up allocation and decoder paths before timing.
    for i in 0 ..< 1000:
      let decoded {.inject.} = Protobuf.decode(encoded, typeof(input))
      checksum += measure
    let start = cpuTime()
    for i in 0 ..< count:
      let decoded {.inject.} = Protobuf.decode(encoded, typeof(input))
      checksum += measure
    let nsPerDecode = (cpuTime() - start) * 1e9 / float(count)
    echo name, ": ", formatFloat(nsPerDecode, ffDecimal, 1),
      " ns/decode (checksum ", checksum, ")"

var packed: Packed
for i in 0 ..< 128:
  packed.values.add int32(i)
var envelope: Envelope
for i in 0 ..< 32:
  envelope.batch.entries.add Entry(id: int32(i), payload: newSeq[byte](32))

benchmark("scalar", Scalar(value: 42), 500_000, int(decoded.value))
benchmark("packed", packed, 100_000, decoded.values.len)
benchmark("nested repeated", envelope, 20_000, decoded.batch.entries.len)
