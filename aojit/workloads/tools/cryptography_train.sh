# py3-cryptography (rust _rust.abi3.so) recording workload: X.509 build/parse/verify, RSA/EC/Ed25519,
# Fernet, AES-GCM, ChaCha20, HKDF/PBKDF2/Scrypt, hashes, serialization, as agents' python uses it.
python3 - <<'PY' || echo "FAIL cryptography: python"
import datetime, os
from cryptography import x509
from cryptography.fernet import Fernet
from cryptography.hazmat.primitives import hashes, serialization, hmac
from cryptography.hazmat.primitives.asymmetric import ec, ed25519, padding, rsa, x25519
from cryptography.hazmat.primitives.ciphers.aead import AESGCM, ChaCha20Poly1305
from cryptography.hazmat.primitives.kdf.hkdf import HKDF
from cryptography.hazmat.primitives.kdf.pbkdf2 import PBKDF2HMAC
from cryptography.hazmat.primitives.kdf.scrypt import Scrypt
from cryptography.x509.oid import NameOID
keys = [rsa.generate_private_key(65537, 2048), ec.generate_private_key(ec.SECP256R1()), ed25519.Ed25519PrivateKey.generate()]
now = datetime.datetime.now(datetime.timezone.utc)
for k in keys:
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, 'agent.example'), x509.NameAttribute(NameOID.ORGANIZATION_NAME, 'Minis')])
    alg = None if isinstance(k, ed25519.Ed25519PrivateKey) else hashes.SHA256()
    cert = (x509.CertificateBuilder().subject_name(name).issuer_name(name).public_key(k.public_key()).serial_number(x509.random_serial_number())
            .not_valid_before(now).not_valid_after(now + datetime.timedelta(days=30))
            .add_extension(x509.SubjectAlternativeName([x509.DNSName('localhost')]), False)
            .add_extension(x509.BasicConstraints(ca=True, path_length=None), True).sign(k, alg))
    pem = cert.public_bytes(serialization.Encoding.PEM)
    c2 = x509.load_pem_x509_certificate(pem); c2.subject.rfc4514_string(); c2.fingerprint(hashes.SHA256())
    c2.verify_directly_issued_by(c2)
    kp = k.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8, serialization.BestAvailableEncryption(b'pw'))
    serialization.load_pem_private_key(kp, b'pw')
bundle = open('/etc/ssl/certs/ca-certificates.crt', 'rb').read()
certs = x509.load_pem_x509_certificates(bundle); [c.subject for c in certs]
r = keys[0]
for i in range(30):
    sig = r.sign(b'msg %d' % i, padding.PSS(padding.MGF1(hashes.SHA256()), padding.PSS.MAX_LENGTH), hashes.SHA256())
    r.public_key().verify(sig, b'msg %d' % i, padding.PSS(padding.MGF1(hashes.SHA256()), padding.PSS.MAX_LENGTH), hashes.SHA256())
    ct = r.public_key().encrypt(b'secret', padding.OAEP(padding.MGF1(hashes.SHA256()), hashes.SHA256(), None))
    r.decrypt(ct, padding.OAEP(padding.MGF1(hashes.SHA256()), hashes.SHA256(), None))
    s = keys[1].sign(b'x', ec.ECDSA(hashes.SHA256())); keys[1].public_key().verify(s, b'x', ec.ECDSA(hashes.SHA256()))
    keys[2].public_key().verify(keys[2].sign(b'y'), b'y')
    x25519.X25519PrivateKey.generate().exchange(x25519.X25519PrivateKey.generate().public_key())
f = Fernet(Fernet.generate_key()); data = os.urandom(1 << 20)
for i in range(20): assert f.decrypt(f.encrypt(data[:50000])) == data[:50000]
for aead in (AESGCM(AESGCM.generate_key(256)), ChaCha20Poly1305(ChaCha20Poly1305.generate_key())):
    n = os.urandom(12); assert aead.decrypt(n, aead.encrypt(n, data, b'ad'), b'ad') == data
HKDF(hashes.SHA256(), 32, b'salt', b'info').derive(b'key'); PBKDF2HMAC(hashes.SHA256(), 32, b'salt', 20000).derive(b'pw')
Scrypt(b'salt', 32, 2**12, 8, 1).derive(b'pw')
for a in (hashes.SHA256(), hashes.SHA512(), hashes.SHA3_256(), hashes.BLAKE2b(64)):
    h = hashes.Hash(a); h.update(data); h.finalize()
m = hmac.HMAC(b'k', hashes.SHA256()); m.update(data); m.finalize()
print('cryptography ok')
PY
echo cryptography-train-ok
