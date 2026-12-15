# Verifica che la firma del server sia valida per la chiave pubblica della .p8, nel formato che Apple controlla.
import json,base64,sys
from cryptography.hazmat.primitives.serialization import load_pem_private_key
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives import hashes
r=json.load(open(sys.argv[1])); bundle,prod,offer=sys.argv[2:5]
k=load_pem_private_key(open('/Users/andreapiani/.secrets/appstoreconnect-SubscriptionKey_B55RA6RRM3.p8','rb').read(),None)
testo='⁣'.join([bundle,r['keyId'],prod,offer,'',r['nonce'],str(r['timestamp'])]).encode()
k.public_key().verify(base64.b64decode(r['signature']),testo,ec.ECDSA(hashes.SHA256()))
print('firma valida, keyId',r['keyId'])
