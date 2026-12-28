"""Sign a standalone release. Requires cryptography and pywin32 on the publisher PC."""
from pathlib import Path
import hashlib,base64,os,sys,re,win32crypt
from cryptography.hazmat.primitives import hashes,serialization
from cryptography.hazmat.primitives.asymmetric import rsa,padding
root=Path(__file__).resolve().parents[1]
secret=Path(os.environ["LOCALAPPDATA"])/"FallowCountyPublisher"/"signing.dpapi"
pub=root/"src/core/release_key.gd"
if sys.argv[1:] == ["--init"]:
    if secret.exists() or pub.exists(): raise SystemExit("Key already initialized")
    key=rsa.generate_private_key(public_exponent=65537,key_size=3072)
    der=key.private_bytes(serialization.Encoding.DER,serialization.PrivateFormat.PKCS8,serialization.NoEncryption())
    secret.parent.mkdir(parents=True,exist_ok=True)
    with secret.open("xb") as f: f.write(win32crypt.CryptProtectData(der,"Fallow County",None,None,None,1))
    pem=key.public_key().public_bytes(serialization.Encoding.PEM,serialization.PublicFormat.SubjectPublicKeyInfo).decode()
    pub.write_text('extends RefCounted\nconst PEM:="""'+pem+'"""\n',encoding="ascii",newline="\n")
    sys.exit(0)
exe=Path(sys.argv[1])
version=re.search(r'^config/version="([0-9.]+)"',(root/"project.godot").read_text(encoding="utf8"),re.M)[1]
if exe.name!="FallowCounty.exe" or exe.stat().st_size<150000000: raise SystemExit("Expected exported game")
key=serialization.load_der_private_key(win32crypt.CryptUnprotectData(secret.read_bytes(),None,None,None,1)[1],None)
verify=serialization.load_pem_public_key(pub.read_text().split('"""')[1].encode())
digest=hashlib.sha256(exe.read_bytes()).hexdigest()
msg=f"FallowCounty-win64|{version}|{exe.stat().st_size}|{digest}".encode()
signature=key.sign(msg,padding.PKCS1v15(),hashes.SHA256())
verify.verify(signature,msg,padding.PKCS1v15(),hashes.SHA256())
(root/"update.txt").write_bytes(msg+b"|"+base64.b64encode(signature)+b"\n")
print(version,digest)
