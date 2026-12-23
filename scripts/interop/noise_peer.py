"""Noise_XX_25519_AESGCM_SHA256 peer for the MusePoolCore interop check.

Speaks over stdin/stdout with 4-byte big-endian length prefixes, using the same
`noise` (noiseprotocol) package muse-cli uses, so the Swift port is checked against
the library that talks to the real gateway.

  noise_peer.py responder   # Swift is the initiator (what the app does)
  noise_peer.py initiator   # Swift is the responder (sanity check of the other side)

After the handshake, every received transport message is decrypted and echoed back
encrypted as b"echo:" + plaintext. An empty plaintext ends the session.
"""
import os
import struct
import sys

from noise.connection import Keypair, NoiseConnection

inp = sys.stdin.buffer
out = sys.stdout.buffer


def read():
    head = inp.read(4)
    if len(head) < 4:
        sys.exit(0)
    (n,) = struct.unpack(">I", head)
    data = inp.read(n)
    if len(data) < n:
        sys.exit(1)
    return data


def write(b):
    out.write(struct.pack(">I", len(b)) + bytes(b))
    out.flush()


role = sys.argv[1] if len(sys.argv) > 1 else "responder"
noise = NoiseConnection.from_name(b"Noise_XX_25519_AESGCM_SHA256")
if role == "responder":
    noise.set_as_responder()
else:
    noise.set_as_initiator()
noise.set_keypair_from_private_bytes(Keypair.STATIC, os.urandom(32))
noise.start_handshake()

if role == "responder":
    noise.read_message(read())
    write(noise.write_message(b""))
    noise.read_message(read())
else:
    write(noise.write_message(b""))
    noise.read_message(read())
    write(noise.write_message(b""))
assert noise.handshake_finished
write(bytes(noise.get_handshake_hash()))

while True:
    pt = noise.decrypt(read())
    if not pt:
        break
    write(noise.encrypt(b"echo:" + bytes(pt)))
