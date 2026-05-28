# Lab 8 — TLS / PKI & Certificates Deep-Dive (CA · Chains · mTLS · ACME) — Scenario & Hints Edition (Hinglish)

> Series ka Lab 8 (final lab): **TLS aur PKI** ko ground-up samjho — apni **CA** banao, server/client certs issue karo, **chain of trust** (intermediate CA), **mTLS** (mutual TLS), aur **ACME** (automated certs via a self-hosted CA). Plus cert troubleshooting/chaos.
> 
> Format: 🎯 scenario → 📋 requirements → ✅ success criteria → 💡 progressive hints (collapsible). End mein **Appendix: Solution Sketches** \+ instructor fault scripts.

* * *

## Table of Contents

  0. Setup, Concepts & Tools
  1. Scenario A — Build a Root CA + server cert + TLS server
  2. Scenario B — Intermediate CA & chain of trust
  3. Scenario C — mTLS (mutual TLS, client certs)
  4. Scenario D — ACME (automated certs, self-hosted CA)
  5. Scenario E — Cert inspection & troubleshooting
  6. Scenario F — Chaos! TLS/PKI troubleshooting
  7. Appendix: Solution Sketches (spoilers!)
  8. Appendix Z: Instructor Fault Scripts
  9. Reference Links



* * *

## 0\. Setup, Concepts & Tools

### Concepts (zaroori foundation)

  * **TLS** = encryption + authentication. Server (aur optionally client) apni identity **certificate** se prove karta hai.
  * **Certificate** = ek public key + identity (subject, **SAN**) jise ek **CA** ne sign kiya. "Trust" iska matlab: client CA ki public key (root) ko pehle se trust karta hai.
  * **PKI (Public Key Infrastructure):** Root CA → (optional) Intermediate CA → leaf (server/client) certs. Client ko **poora chain** validate karna padta hai root tak.
  * **CSR (Certificate Signing Request):** subject + public key, jise CA sign karke cert banati hai. Private key kabhi share nahi hoti.
  * **SAN (Subject Alternative Name):** modern clients **CN ignore karte hain** ; hostname **SAN** mein hona chahiye warna "name mismatch".
  * **mTLS:** server bhi client se cert maangta hai (dono-taraf auth).
  * **ACME:** ek protocol jisse certs **automatically** issue/renew hote hain (Let's Encrypt isi par). Lab mein hum ek **self-hosted ACME CA** (smallstep `step-ca` ya `Pebble`) use karenge — internet ke bina.



### Install
    
    
    # Ubuntu
    sudo apt install -y openssl nginx curl
    sudo apt install -y certbot           # ACME client
    # smallstep (step-ca + step CLI) — self-hosted ACME CA (download from smallstep releases)
    # Rocky
    sudo dnf install -y openssl nginx curl
    sudo dnf install -y certbot
    

Tool| Kaam  
---|---  
`openssl`| keys, CSRs, certs, inspection, test server/client  
`nginx`| TLS/mTLS server  
`curl` / `openssl s_client`| TLS client testing  
`step-ca` / `step` (smallstep)| self-hosted **ACME** CA + client  
`certbot` / `acme.sh`| ACME clients  
  
### Mental map of files
    
    
    CA:      ca.key (private, guard!)   ca.crt (public root, distribute to clients)
    Server:  server.key (private)  server.csr  -> server.crt (signed by CA)
    Client:  client.key (private)  client.csr  -> client.crt (signed by CA)
    Chain:   server.crt + intermediate.crt  = fullchain.crt  (serve this)
    

* * *

## 1\. Scenario A — Build a Root CA + server cert + TLS server

### 🎯 The Scenario

Apni **Root CA** banao, ek **server certificate** issue karo (SAN ke saath), aur ek TLS server chalao jise client CA trust karke validate kare.

### 📋 Requirements

  1. Root CA key + self-signed root cert.
  2. Server key + CSR; CA se sign (with **SAN** = server's hostname/IP).
  3. TLS server (`openssl s_server` ya nginx) serve server.crt.
  4. Client (`openssl s_client`/`curl --cacert ca.crt`) **verify OK** (no errors).



### ✅ Success Criteria

  * `openssl verify -CAfile ca.crt server.crt` → OK.
  * `curl --cacert ca.crt https://<host>:<port>/` → success, no cert warning.
  * `openssl s_client -connect ... -CAfile ca.crt` → `Verify return code: 0 (ok)`.



### 💡 Hints

**Hint 1 — Soch**

  * Steps: (1) CA key + self-signed CA cert, (2) server key, (3) server CSR with SAN, (4) CA signs CSR → server.crt, (5) server serves cert+key, (6) client trusts ca.crt.
  * **SAN is mandatory** modern mein — sirf CN se "name mismatch" aayega. SAN mein DNS/IP daalo.
  * Private keys kabhi network par nahi; sirf CSR (public) sign hota hai.

**Hint 2 — Toolbox**

  * CA: `openssl genrsa -out ca.key 4096`; `openssl req -x509 -new -key ca.key -days 3650 -out ca.crt -subj "/CN=Lab Root CA"`.
  * Server key + CSR: `openssl genrsa -out server.key 2048`; `openssl req -new -key server.key -out server.csr -subj "/CN=web.lab.local"`.
  * Sign with SAN: use an extfile `subjectAltName=DNS:web.lab.local,IP:127.0.0.1` \+ `openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 365 -extfile san.ext -out server.crt`.
  * Server: `openssl s_server -accept 4433 -cert server.crt -key server.key -www` OR nginx with ssl_certificate.
  * Client: `curl --cacert ca.crt https://web.lab.local:4433/` (resolve via /etc/hosts) or `openssl s_client -connect 127.0.0.1:4433 -CAfile ca.crt`.
  * Inspect: `openssl x509 -in server.crt -noout -text`.

**Hint 3 — Skeleton**
    
    
    openssl genrsa -out ca.key 4096
    openssl req -x509 -new -key ca.key -days 3650 -out ca.crt -subj "/CN=Lab Root CA"
    openssl genrsa -out server.key 2048
    openssl req -new -key server.key -out server.csr -subj "/CN=web.lab.local"
    printf "subjectAltName=DNS:web.lab.local,IP:127.0.0.1" > san.ext
    openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 365 -extfile san.ext -out server.crt
    openssl verify -CAfile ca.crt server.crt          # OK
    openssl s_server -accept 4433 -cert server.crt -key server.key -www &
    openssl s_client -connect 127.0.0.1:4433 -CAfile ca.crt </dev/null   # Verify return code: 0
    

Details → Appendix A.

* * *

## 2\. Scenario B — Intermediate CA & chain of trust

### 🎯 The Scenario

Production PKI mein root offline rakhte hain aur ek **intermediate CA** se leaf certs sign karte hain. Ek intermediate CA banao (root se signed), usse server cert sign karo, aur **fullchain** (leaf + intermediate) serve karke client ko root tak validate karao.

### 📋 Requirements

  1. Intermediate CA (key + cert signed by root, with CA:TRUE / pathlen).
  2. Server cert signed by **intermediate**.
  3. Serve **fullchain** (server + intermediate); client trusts only **root**.
  4. Verify chain builds to root.



### ✅ Success Criteria

  * `openssl verify -CAfile ca.crt -untrusted intermediate.crt server.crt` → OK.
  * Client trusting only root + server sending fullchain → `Verify return code: 0`.
  * Agar intermediate na bheja jaaye → "unable to get local issuer certificate" (demonstrate).



### 💡 Hints

**Hint 1 — Soch**

  * Chain: root (trusted by client) → intermediate (signed by root) → leaf (signed by intermediate). Client ko leaf se root tak ek complete chain chahiye.
  * **Server ko intermediate bhejna padta hai** (fullchain) kyunki client ke paas sirf root hota hai. Yeh #1 real-world bug hai ("works in browser, fails in curl/Java").
  * Intermediate cert mein **basicConstraints CA:TRUE** \+ key usage cert-sign hona chahiye.

**Hint 2 — Toolbox**

  * Intermediate key + CSR; sign by root with CA extensions: extfile `basicConstraints=critical,CA:TRUE,pathlen:0` \+ `keyUsage=critical,keyCertSign,cRLSign`.
  * Server CSR signed by intermediate (`-CA intermediate.crt -CAkey intermediate.key`).
  * fullchain: `cat server.crt intermediate.crt > fullchain.crt`.
  * Verify: `openssl verify -CAfile ca.crt -untrusted intermediate.crt server.crt`.
  * Serve fullchain (nginx `ssl_certificate fullchain.crt;`).

**Hint 3 — Skeleton**
    
    
    # intermediate
    openssl genrsa -out int.key 4096
    openssl req -new -key int.key -out int.csr -subj "/CN=Lab Intermediate CA"
    printf "basicConstraints=critical,CA:TRUE,pathlen:0\nkeyUsage=critical,keyCertSign,cRLSign" > int.ext
    openssl x509 -req -in int.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 1825 -extfile int.ext -out int.crt
    # server signed by intermediate
    openssl req -new -key server.key -out server.csr -subj "/CN=web.lab.local"
    openssl x509 -req -in server.csr -CA int.crt -CAkey int.key -CAcreateserial -days 365 -extfile san.ext -out server.crt
    cat server.crt int.crt > fullchain.crt
    openssl verify -CAfile ca.crt -untrusted int.crt server.crt    # OK
    # missing-intermediate demo: serve only server.crt -> client error "unable to get local issuer"
    

Details → Appendix B.

* * *

## 3\. Scenario C — mTLS (mutual TLS, client certs)

### 🎯 The Scenario

Sirf server hi nahi — **client bhi cert se authenticate** kare. Ek client cert issue karo (CA se signed), aur server ko configure karo ki woh client cert **maange aur verify kare**. Bina valid client cert ke access deny ho.

### 📋 Requirements

  1. Client key + cert (CA-signed).
  2. Server (nginx ya `openssl s_server -Verify`) client cert required.
  3. Valid client cert → access; no/invalid cert → rejected.



### ✅ Success Criteria

  * `curl --cacert ca.crt --cert client.crt --key client.key https://...` → success.
  * `curl --cacert ca.crt https://...` (no client cert) → **403/handshake failure** (rejected).



### 💡 Hints

**Hint 1 — Soch**

  * mTLS = do-tarfa: server apna cert deta hai (client verify karta), aur server client se cert maangta hai (server verify karta). Dono ek (ya alag) CA se trust hone chahiye.
  * Server config: client-CA file (jisse client certs verify honge) + "verify client = required".
  * nginx: `ssl_client_certificate <ca.crt>` \+ `ssl_verify_client on`.

**Hint 2 — Toolbox**

  * Client cert: `openssl genrsa -out client.key 2048`; CSR `-subj "/CN=client1"`; sign by CA (extfile `extendedKeyUsage=clientAuth`).
  * nginx: `ssl_client_certificate /path/ca.crt;` \+ `ssl_verify_client on;` (ya `optional` to inspect).
  * Test: `curl --cacert ca.crt --cert client.crt --key client.key https://web.lab.local/` (success) vs without `--cert` (fail).
  * openssl server: `openssl s_server -accept 4433 -cert server.crt -key server.key -CAfile ca.crt -Verify 1`.

**Hint 3 — Skeleton**
    
    
    openssl genrsa -out client.key 2048
    openssl req -new -key client.key -out client.csr -subj "/CN=client1"
    printf "extendedKeyUsage=clientAuth" > client.ext
    openssl x509 -req -in client.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 365 -extfile client.ext -out client.crt
    # nginx: ssl_client_certificate ca.crt; ssl_verify_client on;
    curl --cacert ca.crt --cert client.crt --key client.key https://web.lab.local/   # OK
    curl --cacert ca.crt https://web.lab.local/                                      # rejected (400/403)
    

Details → Appendix C.

* * *

## 4\. Scenario D — ACME (automated certs, self-hosted CA)

### 🎯 The Scenario

Manual signing ki jagah **ACME** se automatic issuance. Internet/Let's Encrypt ke bina, ek **self-hosted ACME CA** (smallstep `step-ca`, ya `Pebble`) chalao aur ek ACME client (`step` ya `certbot`) se cert issue + auto-renew karo.

### 📋 Requirements

  1. Self-hosted ACME CA up (step-ca with ACME provisioner, ya Pebble test server).
  2. ACME client se ek cert issue (HTTP-01 ya DNS-01 challenge).
  3. Cert serve + verify; renewal samjho.



### ✅ Success Criteria

  * ACME flow complete: order → challenge → validation → cert issued.
  * Issued cert client se verify ho (CA root trust ke saath).
  * Renewal command/auto-renew samajh aaye.



### 💡 Hints

**Hint 1 — Soch**

  * ACME automate karta hai: client account banata hai, ek **order** deta hai (domain ke liye), CA ek **challenge** deta hai (HTTP-01 = ek file serve karo `/.well-known/acme-challenge/`, ya DNS-01 = TXT record), client prove karta hai, CA cert issue karta hai. Renewal bhi automatic.
  * Self-hosted ke liye `step-ca` simplest hai: ek local CA jisme ACME provisioner enable hota hai. Client `step ca certificate` ya `certbot --server <acme-dir-url>`.
  * Pebble = Let's Encrypt ka chhota test ACME server (production nahi, testing ke liye).

**Hint 2 — Toolbox**

  * step-ca init: `step ca init` (CA name, DNS, provisioner). ACME provisioner add: `step ca provisioner add acme --type ACME`.
  * Run CA: `step-ca $(step path)/config/ca.json`.
  * Trust root: `step ca root root_ca.crt` → distribute.
  * Issue via step: `step ca certificate web.lab.local web.crt web.key` (or ACME flow).
  * Issue via certbot (ACME): `certbot certonly --standalone --server https://<step-ca>/acme/acme/directory -d web.lab.local` (needs root trust + reachable challenge).
  * Renew: `certbot renew` / `step ca renew`.

**Hint 3 — Skeleton**
    
    
    # smallstep self-hosted ACME CA
    step ca init --name "Lab CA" --dns localhost --address :9000 --provisioner admin
    step ca provisioner add acme --type ACME
    step-ca $(step path)/config/ca.json &          # run CA
    step ca root root_ca.crt                         # export root to trust
    
    # ACME client (certbot) against local CA
    export REQUESTS_CA_BUNDLE=$PWD/root_ca.crt
    certbot certonly --standalone \
      --server https://localhost:9000/acme/acme/directory \
      -d web.lab.local --agree-tos -m admin@lab.local
    # verify issued cert; renewal: certbot renew
    

Details → Appendix D. (Pebble alternative bhi references mein.)

* * *

## 5\. Scenario E — Cert inspection & troubleshooting

### 🎯 The Scenario

TLS debugging ki muscle banao: certs ko deeply inspect karo (subject/issuer/SAN/validity/key), chain verify karo, aur common errors ko intentionally create karke pehchaano (name mismatch, expired, missing intermediate, key mismatch).

### 📋 Requirements

  1. `openssl x509 -text` se cert dissect; SAN/validity/issuer.
  2. Chain verify (`openssl verify`), server-side chain check (`s_client -showcerts`).
  3. Key ↔ cert match check (modulus).
  4. Reproduce + identify 3 classic errors.



### ✅ Success Criteria

  * Cert ke fields confidently padh sako (SAN, NotAfter, issuer).
  * `s_client -showcerts` se served chain dekho.
  * Key/cert mismatch detect karo; "name mismatch"/"expired"/"unable to get local issuer" pehchaano.



### 💡 Hints

**Hint 1 — Soch**

  * Har TLS error ka ek specific cause hota hai: _name mismatch_ = hostname SAN mein nahi; _expired/not yet valid_ = validity/clock; _unable to get local issuer_ = missing intermediate / untrusted root; _key values mismatch_ = cert aur key ka pair nahi.
  * Server actually kaunse certs bhej raha — `s_client -showcerts` sach dikhata hai.

**Hint 2 — Toolbox**

  * Inspect: `openssl x509 -in cert.crt -noout -text` (SAN: `-ext subjectAltName`); dates: `-noout -dates`.
  * Chain from server: `openssl s_client -connect host:443 -showcerts </dev/null`.
  * Verify: `openssl verify -CAfile ca.crt -untrusted int.crt server.crt`.
  * Key↔cert match: compare `openssl x509 -noout -modulus -in cert | md5sum` vs `openssl rsa -noout -modulus -in key | md5sum` (ECDSA: use `-pubkey`).
  * CSR check: `openssl req -in x.csr -noout -text`.

**Hint 3 — Skeleton**
    
    
    openssl x509 -in server.crt -noout -text | less        # subject/issuer/SAN/validity
    openssl x509 -in server.crt -noout -dates
    openssl s_client -connect 127.0.0.1:4433 -showcerts </dev/null
    openssl verify -CAfile ca.crt -untrusted int.crt server.crt
    # key/cert match
    diff <(openssl x509 -noout -modulus -in server.crt | md5sum) \
         <(openssl rsa  -noout -modulus -in server.key | md5sum)
    

Details → Appendix E.

* * *

## 6\. Scenario F — Chaos! TLS/PKI troubleshooting

### 🎯 The Scenario

Instructor ek fault inject karega; candidate diagnose + fix kare. Faults:

  * **Name mismatch:** cert SAN galat/missing → client "name does not match".
  * **Expired / not-yet-valid:** short-lived cert ya clock skew.
  * **Missing intermediate:** server sirf leaf bhej raha → "unable to get local issuer".
  * **Wrong CA / untrusted root:** client galat root trust kar raha.
  * **Key mismatch:** cert aur key alag pairs.
  * **mTLS:** client cert galat CA se / `ssl_verify_client` misconfig.
  * **Protocol/cipher:** TLS version disabled (e.g. client TLS1.0, server min TLS1.2).



### 💡 Hints

**Hint 1 — Methodology**

  * **Error message padho** — TLS errors specific hote hain. `curl -v` aur `openssl s_client` exact reason batate hain.
  * Bottom-up: (1) TCP reachable? (2) handshake start hota hai? (3) cert chain valid? (4) hostname SAN match? (5) dates ok? (6) (mTLS) client cert ok? (7) protocol/cipher overlap?
  * `openssl s_client -connect ... -showcerts` \+ `openssl x509 -text` = 90% answers.

**Hint 2 — Symptom → cause**

curl/openssl error| Root cause| Fix  
---|---|---  
"certificate ... doesn't match" / "Hostname mismatch"| SAN missing/wrong| reissue with correct SAN  
"certificate has expired" / "not yet valid"| validity/clock| reissue; fix `date`/NTP  
"unable to get local issuer certificate"| missing intermediate / untrusted root| serve fullchain; trust correct root  
"self-signed certificate in chain"| wrong/missing root trust| use correct `--cacert`  
"key values mismatch" / "key too small"| cert↔key not a pair| use matching key  
mTLS "400 No required SSL certificate"| client cert missing/wrong CA| present valid client cert  
"no protocols available" / handshake failure| TLS version/cipher mismatch| align min/max TLS + ciphers  
  
**Hint 3 — Diagnostic toolbox**
    
    
    curl -v --cacert ca.crt https://web.lab.local:4433/
    openssl s_client -connect 127.0.0.1:4433 -servername web.lab.local -showcerts </dev/null
    openssl x509 -in server.crt -noout -text -dates -ext subjectAltName
    openssl verify -CAfile ca.crt -untrusted int.crt server.crt
    date                                  # clock skew
    # protocol test:
    openssl s_client -connect host:4433 -tls1_2 ; openssl s_client -connect host:4433 -tls1_3
    

Fixes → Appendix F.

* * *

## 7\. Appendix: Solution Sketches (spoilers!)

**Appendix A — Root CA + server + TLS**
    
    
    openssl genrsa -out ca.key 4096
    openssl req -x509 -new -key ca.key -days 3650 -out ca.crt -subj "/CN=Lab Root CA"
    openssl genrsa -out server.key 2048
    openssl req -new -key server.key -out server.csr -subj "/CN=web.lab.local"
    printf "subjectAltName=DNS:web.lab.local,IP:127.0.0.1" > san.ext
    openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 365 -extfile san.ext -out server.crt
    openssl verify -CAfile ca.crt server.crt
    openssl s_server -accept 4433 -cert server.crt -key server.key -www &
    echo "127.0.0.1 web.lab.local" | sudo tee -a /etc/hosts
    curl --cacert ca.crt https://web.lab.local:4433/
    

**Appendix B — Intermediate + chain**
    
    
    openssl genrsa -out int.key 4096
    openssl req -new -key int.key -out int.csr -subj "/CN=Lab Intermediate CA"
    printf "basicConstraints=critical,CA:TRUE,pathlen:0\nkeyUsage=critical,keyCertSign,cRLSign" > int.ext
    openssl x509 -req -in int.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 1825 -extfile int.ext -out int.crt
    openssl x509 -req -in server.csr -CA int.crt -CAkey int.key -CAcreateserial -days 365 -extfile san.ext -out server.crt
    cat server.crt int.crt > fullchain.crt
    openssl verify -CAfile ca.crt -untrusted int.crt server.crt
    # nginx: ssl_certificate fullchain.crt; ssl_certificate_key server.key;
    

**Appendix C — mTLS**
    
    
    openssl genrsa -out client.key 2048
    openssl req -new -key client.key -out client.csr -subj "/CN=client1"
    printf "extendedKeyUsage=clientAuth" > client.ext
    openssl x509 -req -in client.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 365 -extfile client.ext -out client.crt
    # nginx server block:
    #   ssl_certificate server.crt; ssl_certificate_key server.key;
    #   ssl_client_certificate ca.crt; ssl_verify_client on;
    curl --cacert ca.crt --cert client.crt --key client.key https://web.lab.local/   # OK
    curl --cacert ca.crt https://web.lab.local/                                       # 400/403 rejected
    

**Appendix D — ACME (smallstep)**
    
    
    step ca init --name "Lab CA" --dns localhost --address :9000 --provisioner admin
    step ca provisioner add acme --type ACME
    step-ca $(step path)/config/ca.json &
    step ca root root_ca.crt
    export REQUESTS_CA_BUNDLE=$PWD/root_ca.crt
    certbot certonly --standalone --server https://localhost:9000/acme/acme/directory -d web.lab.local --agree-tos -m admin@lab.local
    # renew: certbot renew --server https://localhost:9000/acme/acme/directory
    # Pebble alternative (LE test server): run pebble, point client --server https://localhost:14000/dir
    

**Appendix E — Inspection**
    
    
    openssl x509 -in server.crt -noout -text
    openssl x509 -in server.crt -noout -dates -ext subjectAltName
    openssl s_client -connect 127.0.0.1:4433 -servername web.lab.local -showcerts </dev/null
    openssl verify -CAfile ca.crt -untrusted int.crt server.crt
    diff <(openssl x509 -noout -modulus -in server.crt|md5sum) <(openssl rsa -noout -modulus -in server.key|md5sum)
    

**Appendix F — Chaos fixes**

Fault| Error seen| Fix  
---|---|---  
wrong/missing SAN| hostname mismatch| reissue cert with correct SAN  
expired| certificate has expired| reissue; check `date`  
missing intermediate| unable to get local issuer| serve `fullchain.crt`  
untrusted root| self-signed in chain| client trusts correct root (`--cacert`)  
key/cert mismatch| key values mismatch| pair matching key+cert  
client cert wrong CA (mTLS)| 400 no required cert| issue client cert from trusted CA  
TLS version off| handshake failure / no protocols| align min/max TLS + ciphers  
  
* * *

## 8\. Appendix Z: Instructor Fault Scripts
    
    
    #!/usr/bin/env bash
    # inject-fault.sh (TLS) — picks one. Don't reveal. Adjust paths.
    F=$(( (RANDOM % 7) + 1 ))
    case $F in
     1) printf "subjectAltName=DNS:wrong.example.com" > san.ext
        openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 365 -extfile san.ext -out server.crt ;; # SAN mismatch
     2) openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days -1 -extfile san.ext -out server.crt 2>/dev/null ;; # expired
     3) cp server.crt fullchain.crt ;;                                  # missing intermediate (serve leaf only)
     4) openssl genrsa -out server.key 2048 ;;                          # key no longer matches cert
     5) sudo sed -i 's/ssl_verify_client on/ssl_verify_client optional_no_ca/' /etc/nginx/sites-enabled/* 2>/dev/null; sudo nginx -s reload ;; # mTLS weakened
     6) sudo date -s "2030-01-01" ;;                                    # clock skew (cert expired-relative)
     7) sudo sed -i 's/TLSv1.2/TLSv1.3/' /etc/nginx/sites-enabled/* 2>/dev/null; sudo nginx -s reload ;; # protocol mismatch for old client
    esac
    echo "Fault injected (#$F). Candidate: diagnose & fix."
    

Reset: restore good `server.crt`/`server.key`/`fullchain.crt` from backups, `nginx -t && nginx -s reload`, fix `date`/NTP.

* * *

## 9\. Reference Links

  * OpenSSL docs — https://docs.openssl.org/
  * OpenSSL Cookbook (Feisty Duck) — https://www.feistyduck.com/library/openssl-cookbook/
  * `openssl x509` man — https://docs.openssl.org/master/man1/openssl-x509/
  * SAN / X.509 (RFC 5280) — https://datatracker.ietf.org/doc/html/rfc5280
  * nginx TLS / mTLS — https://nginx.org/en/docs/http/ngx_http_ssl_module.html
  * ACME protocol (RFC 8555) — https://datatracker.ietf.org/doc/html/rfc8555
  * smallstep step-ca (self-hosted ACME) — https://smallstep.com/docs/step-ca/
  * Pebble (LE test ACME server) — https://github.com/letsencrypt/pebble
  * certbot — https://eff-certbot.readthedocs.io/
  * acme.sh — https://github.com/acmesh-official/acme.sh
  * Let's Encrypt how it works — https://letsencrypt.org/how-it-works/



* * *

_PKI = chain of trust (root → intermediate → leaf). SAN mandatory hai. Server ko fullchain bhejna padta hai. mTLS = dono taraf cert. ACME = automation. Debug:`curl -v` \+ `openssl s_client -showcerts` \+ `openssl x509 -text` har TLS error ka exact cause bata dete hain. 🔐🛠️_
