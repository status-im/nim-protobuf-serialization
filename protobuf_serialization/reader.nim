#Parses the Protobuf binary wire protocol into the specified type.

{.push raises: [], gcsafe.}

import
  std/[typetraits, sets],
  stew/assign2,
  stew/objects,
  stew/shims/macros,
  faststreams/inputs,
  serialization,
  ./[codec, internal, types]

export inputs, serialization, codec, types

proc readValueInternal[T: object](
  stream: InputStream, value: var T, budget: DecodeBudget, silent: bool = false
) {.raises: [SerializationError, IOError].}

proc readFieldInto*[T: not seq and not PBOption](
    stream: InputStream, value: var T, header: FieldHeader, ProtoType: type ProtobufExt
): bool {.raises: [SerializationError, IOError].} =
  unsupportedProtoType ProtoType.FieldType, ProtoType.RootType, ProtoType.fieldName

proc readFieldPackedInto*[T](
    stream: InputStream, value: var T, header: FieldHeader, ProtoType: type ProtobufExt
): bool {.raises: [SerializationError, IOError].} =
  unsupportedProtoType ProtoType.FieldType, ProtoType.RootType, ProtoType.fieldName

proc readFieldInto*[T](
    stream: InputStream,
    value: var T,
    header: FieldHeader,
    ProtoType: type ProtobufExt,
    budget: DecodeBudget,
): bool {.raises: [SerializationError, IOError].} =
  mixin readFieldInto
  if budget.hasSharedLimits():
    raise newException(ProtobufLimitError, "Extension must support DecodeBudget")
  stream.readFieldInto(value, header, ProtoType)

proc readFieldPackedInto*[T](
    stream: InputStream,
    value: var T,
    header: FieldHeader,
    ProtoType: type ProtobufExt,
    budget: DecodeBudget,
    itemsLeft: var int,
): bool {.raises: [SerializationError, IOError].} =
  mixin readFieldPackedInto
  if budget.hasSharedLimits() or itemsLeft != -1:
    raise newException(
      ProtobufLimitError, "Packed extension must support DecodeBudget and itemsLeft"
    )
  stream.readFieldPackedInto(value, header, ProtoType)

proc readFieldInto*[T: not PBOption](
    stream: InputStream,
    value: var seq[T],
    header: FieldHeader,
    ProtoType: type ProtobufExt,
): bool {.raises: [SerializationError, IOError], deprecated: "use extensionDefaults".} =
  var val = default(typeof(value[0]))
  if stream.readFieldInto(val, header, ProtoType):
    value.add move(val)
    true
  else:
    false

proc readFieldIntoWithState*[T: object and not PBOption](
    stream: InputStream,
    value: var T,
    header: FieldHeader,
    ProtoType: type pbytes,
    budget: DecodeBudget = nil,
): bool {.raises: [SerializationError, IOError].} =
  if header.kind() == wireKind(ProtoType):
    let len = stream.readLength()
    if len > 0:
      # TODO: https://github.com/status-im/nim-faststreams/issues/31
      # TODO: check that all bytes were read
      # stream.withReadableRange(len, inner):
      #   inner.readValueInternal(value)

      let inputLen = stream.len()
      if inputLen.isSome() and len > inputLen.get():
        raise (ref ProtobufValueError)(msg: "Missing bytes: " & $len)

      var tmp = newSeqUninit[byte](len)
      if not stream.readInto(tmp):
        raise (ref ProtobufValueError)(msg: "not enough bytes")
      let nestedBudget =
        if budget == nil:
          DecodeBudget()
        else:
          budget
      memoryInput(tmp).readValueInternal(value, nestedBudget)
    true
  else:
    false

proc readFieldInto*[T: object and not PBOption](
    stream: InputStream,
    value: var T,
    header: FieldHeader,
    ProtoType: type pbytes,
    budget: DecodeBudget = nil,
): bool {.raises: [SerializationError, IOError].} =
  let callerState = if budget == nil: nil else: budget.messageState
  if budget != nil:
    budget.messageState = nil
  try:
    stream.readFieldIntoWithState(value, header, ProtoType, budget)
  finally:
    if budget != nil:
      budget.messageState = callerState

proc readFieldInto*[T: not object and (seq[byte] or not seq)](
    stream: InputStream,
    value: var T,
    header: FieldHeader,
    ProtoType: type SomeProto,
    budget: DecodeBudget = nil,
): bool {.raises: [SerializationError, IOError].} =
  if header.kind() == wireKind(ProtoType):
    assign(value, T(stream.readValue(ProtoType)))
    true
  else:
    false

proc readFieldInto*[T: not byte](
    stream: InputStream,
    value: var seq[T],
    header: FieldHeader,
    ProtoType: type SomeProto,
    budget: DecodeBudget = nil,
): bool {.raises: [SerializationError, IOError].} =
  var val = default(T)
  if stream.readFieldInto(val, header, ProtoType, budget):
    value.add move(val)
    true
  else:
    false

proc readFieldInto*(
    stream: InputStream,
    value: var PBOption,
    header: FieldHeader,
    ProtoType: type,
    budget: DecodeBudget = nil,
): bool {.raises: [SerializationError, IOError].} =
  if value.isSome():
    stream.readFieldInto(value.mget(), header, ProtoType, budget)
  else:
    var val: typeof(value.get())
    if stream.readFieldInto(val, header, ProtoType, budget):
      init(value, move(val))
      true
    else:
      false

proc readFieldIntoWithState*[T](
    stream: InputStream,
    value: var T,
    header: FieldHeader,
    ProtoType: type,
    budget: DecodeBudget,
): bool {.raises: [SerializationError, IOError].} =
  # Decoder-owned fields retain local state across merged wire occurrences.
  mixin readFieldInto
  stream.readFieldInto(value, header, ProtoType, budget)

proc readFieldIntoWithState*(
    stream: InputStream,
    value: var PBOption,
    header: FieldHeader,
    ProtoType: type,
    budget: DecodeBudget,
): bool {.raises: [SerializationError, IOError].} =
  mixin readFieldIntoWithState
  if value.isSome():
    stream.readFieldIntoWithState(value.mget(), header, ProtoType, budget)
  else:
    var val: typeof(value.get())
    if stream.readFieldIntoWithState(val, header, ProtoType, budget):
      init(value, move(val))
      true
    else:
      false

template readFieldPackedIntoIt*(
    stream: InputStream,
    header: FieldHeader,
    ProtoType: type SomePrimitive,
    budget, itemsLeft: untyped,
    body: untyped,
): bool =
  # TODO make more efficient
  doAssert header.kind() == WireKind.LengthDelim
  var
    bytes = seq[byte](stream.readValue(pbytes))
    inner = memoryInput(bytes)
    headerElm = FieldHeader.init(header.number, wireKind(ProtoType))
    it {.inject.} = default(distinctBase(ProtoType))
  while inner.readable():
    budget.consumeRepeatedElement(itemsLeft)
    let r = inner.readFieldInto(it, headerElm, ProtoType)
    doAssert r
    body
  true

template readFieldPackedIntoIt*(
    stream: InputStream,
    header: FieldHeader,
    ProtoType: type SomePrimitive,
    body: untyped,
): bool =
  var itemsLeft = -1
  readFieldPackedIntoIt(stream, header, ProtoType, nil, itemsLeft, body)

template readFieldPackedIntoIt*[T: not byte](
    stream: InputStream,
    value: var seq[T],
    header: FieldHeader,
    ProtoType: type SomePrimitive,
    body: untyped,
): bool {.deprecated: "use readFieldPackedIntoIt without the value param".} =
  readFieldPackedIntoIt(stream, header, ProtoType, body)

proc readFieldPackedInto*[T: not byte](
    stream: InputStream,
    value: var seq[T],
    header: FieldHeader,
    ProtoType: type SomePrimitive,
    budget: DecodeBudget,
    itemsLeft: var int,
): bool {.raises: [SerializationError, IOError].} =
  readFieldPackedIntoIt(stream, header, ProtoType, budget, itemsLeft):
    value.add it

proc readFieldPackedInto*[T: not byte](
    stream: InputStream,
    value: var seq[T],
    header: FieldHeader,
    ProtoType: type SomePrimitive,
): bool {.raises: [SerializationError, IOError].} =
  var itemsLeft = -1
  stream.readFieldPackedInto(value, header, ProtoType, nil, itemsLeft)

proc readRepeatedWithBudget[T](
    stream: InputStream,
    value: var T,
    header: FieldHeader,
    ProtoType: type,
    budget: DecodeBudget,
    itemsLeft: var int,
): bool {.raises: [SerializationError, IOError].} =
  mixin supportsPacked, readFieldInto, readFieldPackedInto
  when supportsPacked(T, ProtoType):
    if header.kind() == WireKind.LengthDelim:
      return stream.readFieldPackedInto(value, header, ProtoType, budget, itemsLeft)

  when ProtoType is SomeProto:
    let matches = header.kind() == wireKind(ProtoType)
  else:
    let matches = true # Extensions determine their own wire representation.
  if matches:
    budget.consumeRepeatedElement(itemsLeft)
  stream.readFieldInto(value, header, ProtoType, budget)

proc readValueInternal[T: object](
    stream: InputStream, value: var T, budget: DecodeBudget, silent: bool = false
) {.raises: [SerializationError, IOError].} =
  mixin supportsPacked, readFieldIntoWithState

  inc budget.decodeDepth
  defer:
    dec budget.decodeDepth
    if budget.decodeDepth == 0:
      budget.messageState = nil

  const hasRequired = T.isProto2() or T.isProto()

  when hasRequired:
    var requiredSets: HashSet[int]
    if not silent:
      var i: int = -1
      enumInstanceSerializedFields(value, fieldName, fieldVar):
        inc(i)

        when T.hasCustomPragmaFixed(fieldName, required):
          requiredSets.incl(i)

  if budget.messageState == nil:
    budget.messageState = DecodeMessageState(
      repeatedLeft: newSeq[int](totalSerializedFields(T)),
      children: newSeq[DecodeMessageState](totalSerializedFields(T)),
    )
    var fieldIndex {.used.} = 0
    enumInstanceSerializedFields(value, fieldName, fieldVal):
      when T.hasCustomPragmaFixed(fieldName, maxItems):
        budget.messageState.repeatedLeft[fieldIndex] =
          max(0, T.getCustomPragmaFixed(fieldName, maxItems) - fieldVal.len)
      else:
        budget.messageState.repeatedLeft[fieldIndex] = -1
      inc fieldIndex
  let messageState = budget.messageState

  template withChildState(index: int, merge: bool, body: untyped): untyped =
    block:
      budget.messageState =
        if merge:
          messageState.children[index]
        else:
          nil
      try:
        body
      finally:
        if merge:
          messageState.children[index] = budget.messageState
        budget.messageState = messageState

  when T.hasCustomPragmaFixed(maxDecodeFields):
    var fieldsLeft = T.getCustomPragmaFixed(maxDecodeFields)

  while stream.readable():
    when T.hasCustomPragmaFixed(maxDecodeFields):
      if fieldsLeft == 0:
        raise newException(ProtobufLimitError, "maxDecodeFields exceeded")
      dec fieldsLeft
    budget.consumeField()
    let header = stream.readHeader()
    let headerNum = header.number()
    let pos = stream.pos()
    var i {.used.} = -1
    var knownField = false

    if not headerNum.validFieldNumber(true):
      raise newException(ProtobufReadError, "Invalid field number: " & $headerNum)

    enumInstanceSerializedFields(value, fieldName, fieldVal):
      inc i
      when T.isOneof(fieldName):
        enumOneofFields(typeof(fieldVal), kName, kVal, fName, fTyp):
          const fieldNum = typeof(fieldVal).fieldNumberOf(fName)
          if headerNum == fieldNum:
            protoType(ProtoType, typeof(fieldVal), fTyp, fName)
            knownField =
              case fieldVal.field(kName)
              of kVal:
                withChildState(i, true):
                  stream.readFieldIntoWithState(
                    fieldVal.field(fName), header, ProtoType, budget
                  )
              else:
                var val = default(fTyp)
                withChildState(i, false):
                  if stream.readFieldIntoWithState(val, header, ProtoType, budget):
                    setOneof(fieldVal, kName, kVal, fName, val)
                    messageState.children[i] = budget.messageState
                    true
                  else:
                    false
      else:
        const fieldNum = T.fieldNumberOf(fieldName)
        if headerNum == fieldNum:
          protoType(ProtoType, T, typeof(fieldVal), fieldName)
          knownField =
            when supportsPacked(typeof(fieldVal), ProtoType) or
                (typeof(fieldVal) is seq and typeof(fieldVal) isnot seq[byte]):
              withChildState(i, false):
                readRepeatedWithBudget(
                  stream,
                  fieldVal,
                  header,
                  ProtoType,
                  budget,
                  messageState.repeatedLeft[i],
                )
            elif typeof(fieldVal) is ref and defined(ConformanceTest):
              if fieldVal.isNil:
                fieldVal = new typeof(fieldVal)
              withChildState(i, true):
                stream.readFieldIntoWithState(fieldVal[], header, ProtoType, budget)
            else:
              withChildState(i, true):
                stream.readFieldIntoWithState(fieldVal, header, ProtoType, budget)

          when hasRequired:
            if not silent and knownField:
              requiredSets.excl i

    if not knownField and pos == stream.pos():
      case header.kind()
      of WireKind.Varint:
        stream.skipValue(puint64)
      of WireKind.Fixed64:
        stream.skipValue(fixed64)
      of WireKind.LengthDelim:
        stream.skipValue(pbytes)
      of WireKind.Fixed32:
        stream.skipValue(fixed32)

  when hasRequired:
    if (requiredSets.len != 0):
      raise newException(
        ProtobufReadError, "Message didn't encode a required field: " & $requiredSets
      )

proc readValue*[T: object](
    reader: ProtobufReader, value: var T
) {.raises: [SerializationError, IOError].} =
  static:
    verifySerializable(T)

  # Local accounting must survive nested merges even without shared limits.
  let budget =
    if reader.budget == nil:
      DecodeBudget()
    else:
      reader.budget
  # Public reads decode independent messages, even inside an extension callback.
  let callerState = budget.messageState
  budget.messageState = nil
  try:
    reader.stream.readValueInternal(value, budget)
  finally:
    budget.messageState = callerState
    if reader.closeAfter:
      reader.stream.close()
