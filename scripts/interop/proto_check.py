"""Protobuf cross-check for MusePoolCore.HatchEnvelope against muse-cli's real descriptors.

  proto_check.py decode <hex>   # parse a Swift-encoded NoiseTransportFrame(ServiceRequest(ServiceFrame)), print JSON
  proto_check.py encode         # emit JSON of hex frames Swift must decode (response, chunked body, reset, 3-chunk)

Needs the muse-cli package on sys.path (MUSE_CLI_PKG = .../site-packages/muse_cli).
"""
import json
import os
import sys

from google.protobuf import descriptor_pb2, descriptor_pool, message_factory

pkg = os.environ.get("MUSE_CLI_PKG")
if not pkg:
    sys.exit("MUSE_CLI_PKG not set")

pool = descriptor_pool.DescriptorPool()
for i in (0, 1):
    fd = descriptor_pb2.FileDescriptorProto()
    with open(os.path.join(pkg, f"desc{i}.bin"), "rb") as fh:
        fd.ParseFromString(fh.read())
    pool.Add(fd)


def msg(name):
    return message_factory.GetMessageClass(pool.FindMessageTypeByName(name))


NoiseTransportFrame = msg("ingress_rev_proxy.NoiseTransportFrame")
ServiceRequest = msg("hatch.noise.ServiceRequest")
ServiceResponse = msg("hatch.noise.ServiceResponse")
ServiceFrame = msg("hatch.noise.ServiceFrame")
ApplicationResponse = msg("hatch.noise.ApplicationResponse")

cmd = sys.argv[1]
if cmd == "decode":
    raw = bytes.fromhex(sys.argv[2])
    ntf = NoiseTransportFrame()
    ntf.ParseFromString(raw)
    sr = ServiceRequest()
    sr.ParseFromString(ntf.payload)
    sf = ServiceFrame()
    sf.ParseFromString(sr.payload)
    req = sf.request
    print(json.dumps({
        "chunk_id": ntf.chunk_id, "chunk_index": ntf.chunk_index, "total_chunks": ntf.total_chunks,
        "has_chunk_index": ntf.HasField("chunk_index"), "has_total": ntf.HasField("total_chunks"),
        "service": sr.service, "stream_id": sf.stream_id, "kind": sf.WhichOneof("kind"),
        "verb": req.verb, "path": req.path, "headers": [[h.key, h.value] for h in req.headers],
        "body": req.body.decode("utf-8", "replace"), "end_body": req.end_body,
    }))
elif cmd == "encode":
    def wrap(frame, chunk_id=7, index=0, total=1):
        sr = ServiceResponse(payload=frame.SerializeToString())
        return NoiseTransportFrame(chunk_id=chunk_id, chunk_index=index, total_chunks=total,
                                   payload=sr.SerializeToString()).SerializeToString().hex()

    resp = ServiceFrame(stream_id=3)
    resp.response.status = 200
    h = resp.response.headers.add()
    h.key = "Content-Type"
    h.value = "application/json"
    resp.response.body = b'{"ok":true,"result":{"sessions":[]}}'
    resp.response.end_body = True

    head = ServiceFrame(stream_id=4)
    head.response.status = 500
    head.response.end_body = False
    chunk = ServiceFrame(stream_id=4)
    chunk.body_chunk.data = b"boom"
    chunk.body_chunk.end_body = True

    rst = ServiceFrame(stream_id=5)
    rst.reset.code = 4
    rst.reset.reason = "refused"

    big = ServiceFrame(stream_id=6)
    big.response.status = 200
    big.response.body = b"x" * 150_000
    big.response.end_body = True
    whole = ServiceResponse(payload=big.SerializeToString()).SerializeToString()
    parts = [whole[i:i + 60_000] for i in range(0, len(whole), 60_000)]
    pieces = [NoiseTransportFrame(chunk_id=99, chunk_index=i, total_chunks=len(parts), payload=p)
              .SerializeToString().hex() for i, p in enumerate(parts)]

    print(json.dumps({"response": wrap(resp), "head": wrap(head), "chunk": wrap(chunk), "reset": wrap(rst),
                      "big_parts": pieces, "big_len": len(big.response.body)}))
else:
    sys.exit(f"unknown command {cmd}")
