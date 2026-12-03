import unittest2, stew/byteutils
import ../protobuf_serialization
import ../protobuf_serialization/pkg/results
import ../protobuf_serialization/std/enums

type
  Message {.proto3.} = object
    value {.fieldNumber: 1, pint.}: int32

  Limited {.proto3, maxDecodeFields: 2.} = object
    value {.fieldNumber: 1, pint.}: int32

  NoFields {.proto3, maxDecodeFields: 0.} = object
    value {.fieldNumber: 1, pint.}: int32

  Repeated {.proto3.} = object
    values {.fieldNumber: 1, pint, maxItems: 2.}: seq[int32]

  NoItems {.proto3.} = object
    values {.fieldNumber: 1, pint, maxItems: 0.}: seq[int32]

  Bytes {.proto3.} = object
    value {.fieldNumber: 1.}: seq[byte]

  Batch {.proto3.} = object
    entries {.fieldNumber: 1.}: seq[Repeated]

  Nested {.proto3.} = object
    entry {.fieldNumber: 1.}: Message

  Optional {.proto2.} = object
    entry {.fieldNumber: 1.}: PBOption[default(Message)]

  OptionalResult {.proto2.} = object
    entry {.fieldNumber: 1.}: Opt[Message]

  Legacy = distinct int32
  LegacyMessage {.proto3.} = object
    value {.fieldNumber: 1, ext.}: Legacy

  Custom = distinct int32
  CustomMessage {.proto3.} = object
    value {.fieldNumber: 1, ext.}: Custom

  LimitedNested {.proto3.} = object
    entry {.fieldNumber: 1.}: Repeated

  Strings {.proto3.} = object
    values {.fieldNumber: 1, maxItems: 1.}: seq[string]

  TwoFields {.proto3.} = object
    first {.fieldNumber: 1, pint.}: seq[int32]
    second {.fieldNumber: 2, pint.}: seq[int32]

  IndependentMessages = object
    first: Message
    second: TwoFields
    third: Repeated

  IndependentMessageEnvelope {.proto3.} = object
    value {.fieldNumber: 1, ext.}: IndependentMessages

  LowLevelMessages = object
    first: Message
    second: TwoFields
    third: Repeated
    fourth: Repeated

  LowLevelMessageEnvelope {.proto3.} = object
    value {.fieldNumber: 1, ext.}: LowLevelMessages

  ChoiceKind = enum
    unset
    message

  Choice {.proto3, oneof.} = object
    case kind: ChoiceKind
    of unset: discard
    of message:
      value {.fieldNumber: 1.}: Message

  WithChoice {.proto3.} = object
    choice {.oneof.}: Choice

  Number = distinct int32
  Numbers {.proto3.} = object
    values {.fieldNumber: 1, ext, maxItems: 2.}: seq[Number]

  LegacyNumbers {.proto3.} = object
    values {.fieldNumber: 1, ext.}: seq[Legacy]

  LimitedLegacyNumbers {.proto3.} = object
    values {.fieldNumber: 1, ext, maxItems: 2.}: seq[Legacy]

  Color = enum
    red
    blue

  Colors {.proto3.} = object
    values {.fieldNumber: 1, ext, maxItems: 2.}: seq[Color]

  NestedColors {.proto3.} = object
    entry {.fieldNumber: 1.}: Colors

  OptionalColors {.proto2.} = object
    entry {.fieldNumber: 1.}: PBOption[default(Colors)]

  OptionalResultColors {.proto2.} = object
    entry {.fieldNumber: 1.}: Opt[Colors]

  RepeatedColors {.proto3.} = object
    entries {.fieldNumber: 1.}: seq[Colors]

  ColorChoiceKind = enum
    noColor
    colorMessage
    colorScalar

  ColorChoice {.proto3, oneof.} = object
    case kind: ColorChoiceKind
    of noColor: discard
    of colorMessage:
      value {.fieldNumber: 1.}: Colors
    of colorScalar:
      scalar {.fieldNumber: 2, pint.}: int32

  WithColorChoice {.proto3.} = object
    choice {.oneof.}: ColorChoice

Protobuf.extensionDefaults(Legacy, pint32, defaultSeq = true)
Protobuf.extensionDefaults(Custom, pbytes)
Protobuf.extensionDefaults(Number, pint32, defaultSeq = true)
Protobuf.extensionDefaults(IndependentMessages, pbytes)
Protobuf.extensionDefaults(LowLevelMessages, pbytes)

var legacyCalls, customCalls: int

proc readFieldInto(
    stream: InputStream,
    value: var Legacy,
    header: FieldHeader,
    ProtoType: type ProtobufExt,
): bool =
  inc legacyCalls
  var v: int32
  result = stream.readFieldInto(v, header, pint32)
  value = Legacy(v)

proc readFieldInto(
    stream: InputStream,
    value: var Custom,
    header: FieldHeader,
    ProtoType: type ProtobufExt,
    budget: DecodeBudget,
): bool =
  inc customCalls
  var nested: Message
  result = stream.readFieldInto(nested, header, pbytes, budget)
  value = Custom(nested.value)

proc readFieldInto(
    stream: InputStream,
    value: var Number,
    header: FieldHeader,
    ProtoType: type ProtobufExt,
    budget: DecodeBudget = nil,
): bool =
  var v: int32
  result = stream.readFieldInto(v, header, pint32, budget)
  value = Number(v)

proc readFieldPackedInto(
    stream: InputStream,
    value: var seq[Number],
    header: FieldHeader,
    ProtoType: type ProtobufExt,
    budget: DecodeBudget,
    itemsLeft: var int,
): bool =
  readFieldPackedIntoIt(stream, header, pint32, budget, itemsLeft):
    value.add Number(it)

proc readFieldPackedInto(
    stream: InputStream,
    value: var seq[Legacy],
    header: FieldHeader,
    ProtoType: type ProtobufExt,
): bool =
  inc legacyCalls
  readFieldPackedIntoIt(stream, header, pint32):
    value.add Legacy(it)

proc readFieldInto(
    stream: InputStream,
    value: var IndependentMessages,
    header: FieldHeader,
    ProtoType: type ProtobufExt,
    budget: DecodeBudget,
): bool =
  var bytes: seq[byte]
  if not stream.readFieldInto(bytes, header, pbytes, budget):
    return false
  let inner = memoryInput(bytes)
  defer:
    inner.close()
  value.first = Protobuf.decode(
    seq[byte](inner.readValue(pbytes)), Message, budget = budget
  )
  value.second = Protobuf.decode(
    seq[byte](inner.readValue(pbytes)), TwoFields, budget = budget
  )
  value.third = Protobuf.decode(
    seq[byte](inner.readValue(pbytes)), Repeated, budget = budget
  )
  true

proc readFieldInto(
    stream: InputStream,
    value: var LowLevelMessages,
    header: FieldHeader,
    ProtoType: type ProtobufExt,
    budget: DecodeBudget,
): bool =
  var bytes: seq[byte]
  if not stream.readFieldInto(bytes, header, pbytes, budget):
    return false
  let inner = memoryInput(bytes)
  defer:
    inner.close()
  for _, child in fieldPairs(value):
    if not inner.readFieldInto(child, header, pbytes, budget):
      return false
  true

suite "Decode work limits":
  test "omitted limits need no shared budget":
    check newDecodeBudget(DecodeLimits()) == nil
    let stream = memoryInput("0801".hexToSeqByte)
    let reader = ProtobufReader.init(stream)
    check reader.budget == nil
    var value: Message
    reader.readValue(value)
    check value.value == 1
    check reader.budget == nil

  test "per-message counts duplicates and unknown fields":
    check Protobuf.decode("08010802".hexToSeqByte, Limited).value == 2
    check Protobuf.decode("10010802".hexToSeqByte, Limited).value == 2
    expect ProtobufLimitError:
      discard Protobuf.decode("0801080210".hexToSeqByte, Limited)
    check Protobuf.decode("".hexToSeqByte, NoFields).value == 0
    expect ProtobufLimitError:
      discard Protobuf.decode("80".hexToSeqByte, NoFields)

  test "shared field limit fails before reading excess header":
    let limits = DecodeLimits(maxFields: Opt.some(1))
    check Protobuf.decode("0801".hexToSeqByte, Message, limits = limits).value == 1
    expect ProtobufLimitError:
      discard Protobuf.decode("080180".hexToSeqByte, Message, limits = limits)
    expect ProtobufLimitError:
      discard Protobuf.decode("10010801".hexToSeqByte, Message, limits = limits)
    expect ProtobufLimitError:
      discard Protobuf.decode(
        "0801".hexToSeqByte, Message, limits = DecodeLimits(maxFields: Opt.some(0))
      )

  test "packed and unpacked occurrences share maxItems":
    for wire in ["08010802", "0a020102", "08010a0102", "0a01010802"]:
      check Protobuf.decode(wire.hexToSeqByte, Repeated).values == @[1'i32, 2]
      expect ProtobufLimitError:
        discard Protobuf.decode((wire & "0880").hexToSeqByte, Repeated)
      expect ProtobufLimitError:
        discard Protobuf.decode((wire & "0a0180").hexToSeqByte, Repeated)
    expect ProtobufLimitError:
      discard Protobuf.decode("0a03010280".hexToSeqByte, Repeated)
    check Protobuf.decode("0a00".hexToSeqByte, NoItems).values.len == 0
    expect ProtobufLimitError:
      discard Protobuf.decode("0880".hexToSeqByte, NoItems)

  test "bytes and mismatched wire types are not repeated elements":
    let limits = DecodeLimits(maxRepeatedElements: Opt.some(0))
    check Protobuf.decode("0a03010203".hexToSeqByte, Bytes, limits = limits).value.len ==
      3
    check Protobuf.decode("0d00000000".hexToSeqByte, Repeated, limits = limits).values.len ==
      0

  test "field budgets cross nested and optional messages":
    let limits = DecodeLimits(maxFields: Opt.some(1))
    expect ProtobufLimitError:
      discard Protobuf.decode("0a020801".hexToSeqByte, Nested, limits = limits)
    expect ProtobufLimitError:
      discard Protobuf.decode("0a020801".hexToSeqByte, Optional, limits = limits)
    expect ProtobufLimitError:
      discard Protobuf.decode("0a020801".hexToSeqByte, OptionalResult, limits = limits)
    check Protobuf
      .decode(
        "0a020801".hexToSeqByte,
        OptionalResult,
        limits = DecodeLimits(maxFields: Opt.some(2)),
      ).entry
      .get().value == 1

  test "repeated budgets cross sibling messages and packed fields":
    let wire = "0a030a01010a030a0102".hexToSeqByte
    check Protobuf.decode(
      wire, Batch, limits = DecodeLimits(maxRepeatedElements: Opt.some(4))
    ).entries.len == 2
    expect ProtobufLimitError:
      discard Protobuf.decode(
        wire, Batch, limits = DecodeLimits(maxRepeatedElements: Opt.some(3))
      )
    expect ProtobufLimitError:
      discard Protobuf.decode(
        "0a03010280".hexToSeqByte,
        Repeated,
        limits = DecodeLimits(maxRepeatedElements: Opt.some(2)),
      )

  test "budgets can be shared explicitly between decodes":
    let budget = newDecodeBudget(DecodeLimits(maxFields: Opt.some(1)))
    discard Protobuf.decode("0801".hexToSeqByte, Message, budget = budget)
    expect ProtobufLimitError:
      discard Protobuf.decode("0801".hexToSeqByte, Message, budget = budget)

  test "legacy extensions remain unlimited but cannot bypass budgets":
    legacyCalls = 0
    discard Protobuf.decode("0801".hexToSeqByte, LegacyMessage)
    check legacyCalls == 1
    expect ProtobufLimitError:
      discard Protobuf.decode(
        "0801".hexToSeqByte,
        LegacyMessage,
        limits = DecodeLimits(maxFields: Opt.some(1)),
      )
    check legacyCalls == 1

  test "extension receives the shared budget after counting its field":
    customCalls = 0
    expect ProtobufLimitError:
      discard Protobuf.decode(
        "0a020801".hexToSeqByte,
        CustomMessage,
        limits = DecodeLimits(maxFields: Opt.some(0)),
      )
    check customCalls == 0
    expect ProtobufLimitError:
      discard Protobuf.decode(
        "0a020801".hexToSeqByte,
        CustomMessage,
        limits = DecodeLimits(maxFields: Opt.some(1)),
      )
    check customCalls == 1
    check int32(
      Protobuf.decode(
        "0a020801".hexToSeqByte,
        CustomMessage,
        limits = DecodeLimits(maxFields: Opt.some(2)),
      ).value
    ) == 1

  test "built-in enum extensions support shared budgets":
    check Protobuf.decode(
      "0a020001".hexToSeqByte,
      Colors,
      limits = DecodeLimits(maxRepeatedElements: Opt.some(2)),
    ).values == @[red, blue]
    expect ProtobufLimitError:
      discard Protobuf.decode(
        "0a03008001".hexToSeqByte,
        Colors,
        limits = DecodeLimits(maxRepeatedElements: Opt.some(1)),
      )

  test "discarded enum elements still exhaust maxItems":
    for wire in ["0a0202020a0180", "080208020880", "0a010208020a0180"]:
      expect ProtobufLimitError:
        discard Protobuf.decode(wire.hexToSeqByte, Colors)

  test "merged messages carry retained values but reset discarded counts":
    for wire in [
      "0a04080208020a020800", "0a040a0202020a030a0100", "0a0208020a030a01020a020800"
    ]:
      let bytes = wire.hexToSeqByte
      check Protobuf.decode(bytes, NestedColors).entry.values == @[red]
      check Protobuf.decode(bytes, OptionalColors).entry.get().values == @[red]
      check Protobuf.decode(bytes, OptionalResultColors).entry.get().values == @[red]
      check Protobuf.decode(bytes, WithColorChoice).choice.value.values == @[red]
      let limits = DecodeLimits(maxRepeatedElements: Opt.some(2))
      expect ProtobufLimitError:
        discard Protobuf.decode(bytes, NestedColors, limits = limits)
      expect ProtobufLimitError:
        discard Protobuf.decode(bytes, OptionalColors, limits = limits)
      expect ProtobufLimitError:
        discard Protobuf.decode(bytes, OptionalResultColors, limits = limits)
      expect ProtobufLimitError:
        discard Protobuf.decode(bytes, WithColorChoice, limits = limits)
    for wire in ["0a04080008010a020800", "0a04080008010a030a0100"]:
      let bytes = wire.hexToSeqByte
      expect ProtobufLimitError:
        discard Protobuf.decode(bytes, NestedColors)
      expect ProtobufLimitError:
        discard Protobuf.decode(bytes, OptionalColors)
      expect ProtobufLimitError:
        discard Protobuf.decode(bytes, OptionalResultColors)
      expect ProtobufLimitError:
        discard Protobuf.decode(bytes, WithColorChoice)

  test "separate repeated messages keep independent local allowances":
    let value = Protobuf.decode("0a04080208020a0408020800".hexToSeqByte, RepeatedColors)
    check value.entries.len == 2
    check value.entries[0].values.len == 0
    check value.entries[1].values == @[red]

  test "replacing a oneof message resets its local allowance":
    let value =
      Protobuf.decode("0a040800080110000a020800".hexToSeqByte, WithColorChoice)
    check value.choice.value.values == @[red]
    expect ProtobufLimitError:
      discard Protobuf.decode("0a040800080112000a020800".hexToSeqByte, WithColorChoice)

  test "shared budgets do not retain local state between root decodes":
    let budget = newDecodeBudget(DecodeLimits(maxFields: Opt.some(100)))
    for i in 0 ..< 2:
      discard
        Protobuf.decode("0a0408020802".hexToSeqByte, NestedColors, budget = budget)
    expect ProtobufLimitError:
      discard Protobuf.decode(
        "0a04080008010a020800".hexToSeqByte, NestedColors, budget = budget
      )
    check Protobuf.decode("0a020800".hexToSeqByte, NestedColors, budget = budget).entry.values ==
      @[red]

  test "oneof message budgets include nested fields":
    expect ProtobufLimitError:
      discard Protobuf.decode(
        "0a020801".hexToSeqByte,
        WithChoice,
        limits = DecodeLimits(maxFields: Opt.some(1)),
      )
    check Protobuf.decode(
      "0a020801".hexToSeqByte, WithChoice, limits = DecodeLimits(maxFields: Opt.some(2))
    ).choice.value.value == 1

  test "maxItems bounds merged nested messages and strings":
    expect ProtobufLimitError:
      discard Protobuf.decode("0a04080108020a020880".hexToSeqByte, LimitedNested)
    expect ProtobufLimitError:
      discard Protobuf.decode("0a01610a80".hexToSeqByte, Strings)

  test "repeated budget is shared by different fields":
    check Protobuf.decode(
      "08011002".hexToSeqByte,
      TwoFields,
      limits = DecodeLimits(maxRepeatedElements: Opt.some(2)),
    ).second == @[2'i32]
    expect ProtobufLimitError:
      discard Protobuf.decode(
        "08011080".hexToSeqByte,
        TwoFields,
        limits = DecodeLimits(maxRepeatedElements: Opt.some(1)),
      )

  test "limit failure leaves excess payload unread":
    var stream = memoryInput("08010880".hexToSeqByte)
    let reader = ProtobufReader.init(
      stream,
      closeAfter = false,
      limits = DecodeLimits(maxRepeatedElements: Opt.some(1)),
    )
    var value: Repeated
    expect ProtobufLimitError:
      reader.readValue(value)
    check stream.pos() == 3
    check value.values == @[1'i32]
    stream.close()

  test "custom repeated extensions charge packed and unpacked elements":
    for wire in ["08010a0102", "0a01010802"]:
      let value = Protobuf.decode(
        wire.hexToSeqByte,
        Numbers,
        limits = DecodeLimits(maxRepeatedElements: Opt.some(2)),
      )
      check value.values.len == 2
      check int32(value.values[1]) == 2
      expect ProtobufLimitError:
        discard Protobuf.decode((wire & "0a0180").hexToSeqByte, Numbers)
      expect ProtobufLimitError:
        discard Protobuf.decode(
          wire.hexToSeqByte,
          Numbers,
          limits = DecodeLimits(maxRepeatedElements: Opt.some(1)),
        )

  test "legacy packed extensions cannot bypass local or shared limits":
    legacyCalls = 0
    check Protobuf.decode("08010a0102".hexToSeqByte, LegacyNumbers).values.len == 2
    check legacyCalls == 2
    expect ProtobufLimitError:
      discard Protobuf.decode("0a0101".hexToSeqByte, LimitedLegacyNumbers)
    expect ProtobufLimitError:
      discard Protobuf.decode(
        "0a0101".hexToSeqByte,
        LegacyNumbers,
        limits = DecodeLimits(maxRepeatedElements: Opt.some(2)),
      )
    check legacyCalls == 2

  test "negative runtime limits are invalid":
    expect ProtobufValueError:
      discard Protobuf.decode(
        "".hexToSeqByte, Message, limits = DecodeLimits(maxFields: Opt.some(-1))
      )
    expect ProtobufValueError:
      discard Protobuf.decode(
        "".hexToSeqByte,
        Message,
        limits = DecodeLimits(maxRepeatedElements: Opt.some(-1)),
      )

  test "extension decodes isolate local state across independent schemas":
    let bytes = "0a0b0208010210020408030804".hexToSeqByte
    let value = Protobuf.decode(bytes, IndependentMessageEnvelope)
    check value.value.first.value == 1
    check value.value.second.second == @[2'i32]
    check value.value.third.values == @[3'i32, 4]
    expect ProtobufLimitError:
      discard Protobuf.decode(
        "0a0b0208010006080108020803".hexToSeqByte, IndependentMessageEnvelope
      )

  test "independent extension decodes still share global counters":
    let bytes = "0a0b0208010210020408030804".hexToSeqByte
    discard Protobuf.decode(
      bytes, IndependentMessageEnvelope,
      limits = DecodeLimits(maxFields: Opt.some(5), maxRepeatedElements: Opt.some(3)),
    )
    expect ProtobufLimitError:
      discard Protobuf.decode(
        bytes, IndependentMessageEnvelope, limits = DecodeLimits(maxFields: Opt.some(4))
      )
    expect ProtobufLimitError:
      discard Protobuf.decode(
        bytes, IndependentMessageEnvelope,
        limits = DecodeLimits(maxRepeatedElements: Opt.some(2)),
      )

  test "low-level extension reads isolate schemas and local allowances":
    let bytes = "0a1002080102100204080308040408050806".hexToSeqByte
    let value = Protobuf.decode(bytes, LowLevelMessageEnvelope)
    check value.value.first.value == 1
    check value.value.second.second == @[2'i32]
    check value.value.third.values == @[3'i32, 4]
    check value.value.fourth.values == @[5'i32, 6]
    expect ProtobufLimitError:
      discard Protobuf.decode(
        "0a0c020801000608010802080300".hexToSeqByte, LowLevelMessageEnvelope
      )

  test "low-level extension reads retain shared counters":
    let bytes = "0a1002080102100204080308040408050806".hexToSeqByte
    discard Protobuf.decode(
      bytes, LowLevelMessageEnvelope,
      limits = DecodeLimits(maxFields: Opt.some(7), maxRepeatedElements: Opt.some(5)),
    )
    expect ProtobufLimitError:
      discard Protobuf.decode(
        bytes, LowLevelMessageEnvelope, limits = DecodeLimits(maxFields: Opt.some(6))
      )
    expect ProtobufLimitError:
      discard Protobuf.decode(
        bytes, LowLevelMessageEnvelope,
        limits = DecodeLimits(maxRepeatedElements: Opt.some(4)),
      )
