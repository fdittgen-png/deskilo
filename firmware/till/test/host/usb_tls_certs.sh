#!/usr/bin/env bash
# #4906 -- the certificates of one usb_tls_test run, into $1: a CA, the board's name on a CA certificate (EC and RSA),
# another name, a self-signed one and one signed with SHA-1. Keys are made for the run only.
set -euo pipefail
d=$1
mkdir -p "$d"
cd "$d"
printf '[req]\ndistinguished_name=dn\n[dn]\n[v3_ca]\nbasicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign,cRLSign\n' > cfg
openssl ecparam -name prime256v1 -genkey -noout -out ca.key
openssl req -x509 -new -sha256 -key ca.key -subj "/CN=Run CA" -days 2 -config cfg -extensions v3_ca -out ca.crt
sign() {   # name, CN, key, digest
  openssl req -new -key "$3" -subj "/CN=$2" -config cfg -out "$1.csr"
  openssl x509 -req -"$4" -in "$1.csr" -CA ca.crt -CAkey ca.key -CAcreateserial -days 2 -out "$1.crt" 2>/dev/null
}
for n in good other self sha1; do openssl ecparam -name prime256v1 -genkey -noout -out $n.key; done
openssl genrsa -out rsa.key 2048 2>/dev/null
sign good till.example good.key sha256
sign other other.example other.key sha256
sign rsa till.example rsa.key sha256
sign sha1 till.example sha1.key sha1
openssl req -x509 -new -sha256 -key self.key -subj "/CN=till.example" -days 2 -config cfg -out self.crt
