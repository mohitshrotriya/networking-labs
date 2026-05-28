# VPN Lab — IPSec & SSL/TLS (OpenVPN) with Sample Clients & Servers — Scenario & Hints Edition (Hinglish)

> Series ka agla lab: **VPNs** — (1) **IPSec** (strongSwan, IKEv2, kernel ESP) site-to-site, aur (2) **SSL/TLS VPN** (OpenVPN) server + clients (PKI, static-key, routed/bridged). Plus ek **chaos troubleshooting** challenge dono ke faults ke saath. Sample server **aur** client configs Appendix mein diye gaye hain.
> 
> Format wahi: 🎯 scenario → 📋 requirements → ✅ success criteria → 💡 progressive hints (collapsible). End mein **Appendix: Sample Configs & Solution Sketches** \+ **instructor fault scripts**. Pehle khud try karo, atko to hint kholo.

* * *

## Table of Contents

  0. Setup, Concepts, Topology & Tools
  1. Scenario A — IPSec site-to-site (strongSwan, IKEv2, PSK)
  2. Scenario B — SSL/TLS VPN: OpenVPN server + client (PKI/tun)
  3. Scenario C — OpenVPN variations & multiple sample clients
  4. Scenario D — Chaos! VPN troubleshooting (IPSec + SSL)
  5. Appendix: Sample Configs & Solution Sketches (spoilers!)
  6. Appendix Z: Instructor Fault-Injection & Reset
  7. Reference Links



* * *

## 0\. Setup, Concepts, Topology & Tools

### IPSec vs SSL VPN — pehle concept (zaroori)

| **IPSec**| **SSL/TLS VPN (OpenVPN)**  
---|---|---  
Layer| L3 (kernel **ESP** encrypts IP packets)| userspace, TLS over UDP/TCP, virtual `tun`/`tap`  
Key exchange| **IKEv2** (UDP **500** , NAT-T UDP **4500**)| TLS handshake (certs)  
Data protocol| **ESP** = IP protocol **50** (ya UDP 4500 with NAT-T)| UDP/TCP **1194** (default)  
Typical use| site-to-site, interoperable (Cisco/Juniper/etc.)| remote-access "road warrior", firewall/NAT friendly  
Auth| PSK ya certificates ya EAP| certificates (+ optional `tls-auth`/`tls-crypt`)  
Linux server| **strongSwan** (ya Libreswan)| **OpenVPN** (ya OpenConnect/`ocserv` = AnyConnect-style)  
  
**Mental model:** IPSec "wire ke andar IP packets ko encrypt" karta hai (kernel level, ESP). OpenVPN ek **TLS tunnel** banata hai aur usme traffic daalta hai (userspace). Dono ka maksad same: encrypted private tunnel.

### Topology (do gateways + LAN behind each, ek underlay)
    
    
      [ LAN-A 10.10.1.0/24 ]        underlay 198.51.100.0/24        [ LAN-B 10.10.2.0/24 ]
           hostA ---- gwA (198.51.100.1) ====[ WAN ]==== gwB (198.51.100.2) ---- hostB
                           \__ IPSec S2S protects 10.10.1.0/24 <-> 10.10.2.0/24 __/
    
      OpenVPN (remote-access):  client ====TLS/UDP 1194====> ovpn-server (198.51.100.1), VPN 10.8.0.0/24
    

> ### ⚠️ Environment note (padh lo)
> 
> IPSec aur OpenVPN **daemons** chalti hain (charon, openvpn). Inhe alag-alag "machines" par chalana sabse saaf hai:
> 
>   * **Recommended:** do chhoti **VMs** ya **containers** (`systemd-nspawn`/Docker) — har gateway/server ek machine. Daemons ke config files clash nahi karte.
>   * **OpenVPN namespaces mein theek chalta hai** (`ip netns exec <ns> openvpn --config <file>` — config path arg leta hai, tun usi ns mein banta hai). Series ke namespace style mein OpenVPN aaram se fit hota hai.
>   * **IPSec/strongSwan ke liye VMs/containers behtar hain** (charon + vici socket + per-host config). Namespaces mein possible hai par advanced (har side ko apna config-dir + alag charon chahiye). Lab ke liye 2 VMs use karo to easiest.
> 

> 
> Addressing wahi rakho (gwA/gwB/underlay/LAN) chahe VM ho ya namespace.

### Tools
    
    
    # Ubuntu
    sudo apt install -y strongswan strongswan-swanctl openvpn easy-rsa openssl tcpdump iproute2
    # Rocky
    sudo dnf install -y strongswan openvpn easy-rsa openssl tcpdump iproute
    

Tool| Kaam  
---|---  
`strongswan` / `swanctl`| IPSec IKEv2 daemon + control  
`ipsec` (legacy starter)| classic ipsec.conf-based control (alternative)  
`openvpn`| SSL/TLS VPN server & client  
`easy-rsa` / `openssl`| PKI (CA, server/client certs)  
`tcpdump`| dekho ESP (proto 50) / IKE (udp 500/4500) / OpenVPN (udp 1194)  
`ip xfrm state/policy`| IPSec SA/policy inspect (kernel)  
  
### ⚠️ Firewall reminder (VPN ka #1 silent killer)

  * **IPSec:** allow **UDP 500** (IKE), **UDP 4500** (NAT-T), aur **ESP = IP protocol 50**.
  * **OpenVPN:** allow **UDP (ya TCP) 1194** (ya jo port chuno).
  * MTU bhi: tunnels overhead add karte hain (IPSec ~50–60B, OpenVPN ~40–60B) → bade transfer atke to inner MTU/`mssfix` ghatao.



* * *

## 1\. Scenario A — IPSec site-to-site (strongSwan, IKEv2, PSK)

### 🎯 The Scenario

Do offices (gwA, gwB) ko **IPSec site-to-site tunnel** se jodo taaki **LAN-A (10.10.1.0/24)** aur **LAN-B (10.10.2.0/24)** ke beech traffic **encrypted** ho. IKEv2 + **pre-shared key (PSK)** use karo. `hostA → ping hostB` traffic ESP mein protected jaaye.

### 📋 Requirements

  1. Dono gateways par strongSwan, ek connection definition (IKEv2, PSK).
  2. **Traffic selectors:** local/remote subnets (LAN-A ↔ LAN-B). Dono ends par **mirror** hone chahiye.
  3. Matching **proposals** (IKE + ESP cipher/DH) dono taraf.
  4. Tunnel up → `hostA ping hostB` works; traffic ESP-protected.



### ✅ Success Criteria

  * `swanctl --list-sas` → IKE SA `ESTABLISHED` \+ CHILD SA `INSTALLED`.
  * `hostA → ping 10.10.2.x` ✅.
  * `tcpdump -ni <underlay> esp` (ya `proto 50` / `udp port 4500`) par encrypted ESP dikhe — payload readable nahi.
  * `ip xfrm state` par SAs dikhein.



### 💡 Hints

**Hint 1 — Soch**

  * IPSec do phases: **IKE (phase 1)** secure channel banata hai + authenticate karta hai (PSK/cert); phir **CHILD/ESP SA (phase 2)** actual data ko encrypt karta hai.
  * Dono ends ka **PSK same** , **IDs match** (leftid/rightid), aur **traffic selectors mirror** hone chahiye — warna "no matching proposal" / "TS unacceptable" errors.
  * **Proposals (cipher/integrity/DH) overlap** hone chahiye dono taraf, warna IKE negotiate nahi karega.
  * Data protocol **ESP (proto 50)** hai — TCP/UDP nahi. Firewall mein ESP + UDP 500/4500 allow.

**Hint 2 — Toolbox**

  * Modern config: `/etc/swanctl/swanctl.conf` (connections{} + secrets{}). Load: `swanctl --load-all`. Initiate: `swanctl --initiate --child <name>`. Status: `swanctl --list-sas`, `swanctl --list-conns`.
  * Service: `systemctl enable --now strongswan` (charon).
  * Legacy alternative: `/etc/ipsec.conf` (`conn`...) + `/etc/ipsec.secrets` (PSK), control `ipsec up <conn>` / `ipsec statusall`.
  * Kernel inspect: `ip xfrm state`, `ip xfrm policy`.
  * Capture: `tcpdump -ni <ul> esp or udp port 500 or udp port 4500`.
  * Logs: `journalctl -u strongswan -f` (charon debug).
  * Sample full configs → **Appendix A**.

**Hint 3 — Skeleton**
    
    
    # /etc/swanctl/swanctl.conf  (gwA side; gwB mirrors local/remote)
    connections { s2s {
        version = 2
        local_addrs = 198.51.100.1 ; remote_addrs = 198.51.100.2
        local  { auth = psk ; id = gwA }
        remote { auth = psk ; id = gwB }
        children { net-net {
            local_ts = 10.10.1.0/24 ; remote_ts = 10.10.2.0/24
            esp_proposals = aes256-sha256-modp2048 ; start_action = trap
        } }
        proposals = aes256-sha256-modp2048
    } }
    secrets { ike-psk { id-1 = gwA ; id-2 = gwB ; secret = "SuperSecretLabKey123" } }
    
    # both gateways:
    systemctl restart strongswan ; swanctl --load-all
    swanctl --initiate --child net-net      # from one side
    swanctl --list-sas                      # ESTABLISHED / INSTALLED
    ip netns/vm: hostA ping 10.10.2.x ; tcpdump -ni ul esp
    

Full configs → Appendix A.

> **Bonus (remote-access / road-warrior IPSec):** Same strongSwan ek roaming client ke liye **virtual IP pool** (`pools`) + EAP/cert auth de sakta hai (`rightsourceip`/`pools`, `eap-mschapv2`). Site-to-site samajhne ke baad yeh try karo — config hint Appendix A ke end mein.

* * *

## 2\. Scenario B — SSL/TLS VPN: OpenVPN server + client (PKI/tun)

### 🎯 The Scenario

Ek **remote-access SSL VPN** banao OpenVPN se: ek **server** (gwA/ovpn-server) aur ek **client** jo TLS over UDP 1194 se connect kare. Routed mode (`tun`), VPN subnet **10.8.0.0/24** , aur server LAN-A ka route client ko push kare. Certificate-based auth (chhoti PKI easy-rsa se).

### 📋 Requirements

  1. PKI: CA, server cert/key, client cert/key, DH params (easy-rsa).
  2. **server.conf** : `dev tun`, `server 10.8.0.0 255.255.255.0`, push route to LAN-A, GCM cipher.
  3. **client.ovpn** : `remote <server> 1194`, ca/cert/key, `remote-cert-tls server`.
  4. Client connect → VPN IP mile (10.8.0.x), server tunnel IP ping ho, LAN-A reachable.



### ✅ Success Criteria

  * Client log: `Initialization Sequence Completed`.
  * Client ko `10.8.0.x` mile (`ip addr show tun0`); `ping 10.8.0.1` (server VPN IP) ✅.
  * Pushed route ke through LAN-A reachable.
  * `tcpdump -ni <ul> udp port 1194` par encrypted OpenVPN traffic.



### 💡 Hints

**Hint 1 — Soch**

  * OpenVPN ek **TLS handshake** se mutual-auth karta hai (CA dono ko sign karti hai), phir ek encrypted tunnel banata hai aur usme IP packets daalta hai. Server ek **virtual subnet** se clients ko IP deta hai.
  * Server ko **IP forwarding** \+ (agar clients ko LAN-A chahiye) **NAT/route** chahiye; client ko server **push routes** deta hai.
  * `dev tun` = routed (L3), simple & common. `dev tap` = bridged (L2), tab jab broadcast/same-subnet chahiye.
  * Firewall: UDP 1194 server par khula ho.

**Hint 2 — Toolbox**

  * PKI (easy-rsa): `make-cadir ~/ovpn-ca && cd ~/ovpn-ca` → `./easyrsa init-pki` → `build-ca nopass` → `gen-req server nopass` \+ `sign-req server server` → `gen-req client nopass` \+ `sign-req client client` → `gen-dh`.
  * Server run: `openvpn --config /etc/openvpn/server.conf` (ya namespace: `ip netns exec srv openvpn --config server.conf`).
  * Server side enable forwarding: `sysctl -w net.ipv4.ip_forward=1`.
  * Client run: `openvpn --config client.ovpn`.
  * Inspect: client `ip addr show tun0`, server status file (`status openvpn-status.log`).
  * Capture: `tcpdump -ni <ul> udp port 1194`.
  * Full server.conf + client.ovpn → **Appendix B**.

**Hint 3 — Skeleton**
    
    
    # PKI
    make-cadir ~/ovpn-ca && cd ~/ovpn-ca
    ./easyrsa init-pki ; ./easyrsa build-ca nopass
    ./easyrsa gen-req server nopass ; ./easyrsa sign-req server server
    ./easyrsa gen-req client nopass ; ./easyrsa sign-req client client
    ./easyrsa gen-dh
    
    # server.conf (key lines)
    #   dev tun ; proto udp ; port 1194
    #   ca ca.crt ; cert server.crt ; key server.key ; dh dh.pem
    #   server 10.8.0.0 255.255.255.0 ; topology subnet
    #   push "route 10.10.1.0 255.255.255.0"
    #   cipher AES-256-GCM ; keepalive 10 60 ; verb 3
    sysctl -w net.ipv4.ip_forward=1
    openvpn --config server.conf
    
    # client.ovpn (key lines)
    #   client ; dev tun ; proto udp ; remote 198.51.100.1 1194
    #   ca ca.crt ; cert client.crt ; key client.key
    #   remote-cert-tls server ; cipher AES-256-GCM ; verb 3
    openvpn --config client.ovpn
    # verify: ip addr show tun0 ; ping 10.8.0.1
    

Full configs → Appendix B.

* * *

## 3\. Scenario C — OpenVPN variations & multiple sample clients

### 🎯 The Scenario

Production-jaise touches add karo:

  * **(C1) Multiple clients:** do alag client certs (`client1`, `client2`), dono ek saath connect, alag VPN IPs. Server ko **client-config-dir** se ek client ko fixed IP do.
  * **(C2) Push DNS + redirect-gateway:** client ka saara internet traffic VPN se jaaye (full-tunnel) + DNS push.
  * **(C3) tls-crypt:** control channel ko aur harden karo (`tls-crypt ta.key`).
  * **(C4 Bonus) static-key & tap:** ek simple **pre-shared static key** point-to-point tunnel (PKI ke bina), aur **`dev tap`** (bridged L2) ka concept.



### 📋 Requirements

  1. C1: 2 client certs; dono connect; server status mein dono dikhein; ek client ko fixed IP (CCD).
  2. C2: client config mein full-tunnel + DNS (verify default route VPN se).
  3. C3: `tls-crypt` dono taraf (handshake harden).
  4. C4: static-key tunnel up (ek server-ek client, no CA); tap vs tun difference samjho.



### ✅ Success Criteria

  * Server status file mein **2 connected clients** , alag IPs (ek fixed).
  * Full-tunnel client ka default route `tun0` se; DNS pushed.
  * `tls-crypt` ke bina connect fail / ke saath success (mismatch test).
  * static-key tunnel se ping ✅ (PKI ke bina).



### 💡 Hints

**Hint 1 — Soch**

  * Har client ka **alag cert** (same CA se signed) hota hai — server CN/cert se identify karta hai. Fixed IP ke liye **client-config-dir (CCD)** mein per-client file (`ifconfig-push`).
  * **Full-tunnel** = `redirect-gateway def1` push karo → client ka 0.0.0.0/0 VPN se. DNS push `dhcp-option DNS ...`.
  * **tls-crypt/tls-auth** ek pre-shared key se control-channel ko encrypt/authenticate karta hai (DoS & scanning protection). Dono ends par **same** ta.key.
  * **static-key** mode PKI skip karta hai (lab/quick p2p ke liye) par scale/secrecy kam — sirf 2 endpoints.

**Hint 2 — Toolbox**

  * More clients: `./easyrsa gen-req client2 nopass ; ./easyrsa sign-req client client2`. Naya `client2.ovpn`.
  * CCD: server.conf mein `client-config-dir /etc/openvpn/ccd`; file `/etc/openvpn/ccd/client1` → `ifconfig-push 10.8.0.10 255.255.255.0`. Also `ccd-exclusive` optional.
  * Full-tunnel: server `push "redirect-gateway def1"`, `push "dhcp-option DNS 10.8.0.1"`.
  * tls-crypt: `openvpn --genkey secret ta.key`; server + client mein `tls-crypt ta.key`.
  * static-key: `openvpn --genkey secret static.key`; server `dev tun ; ifconfig 10.9.0.1 10.9.0.2 ; secret static.key`; client `dev tun ; ifconfig 10.9.0.2 10.9.0.1 ; secret static.key ; remote <ip>`.
  * tap: `dev tap` \+ bridge it into a LAN bridge (L2). Sample → Appendix C.

**Hint 3 — Skeleton**
    
    
    # C1 multi-client + CCD
    echo 'client-config-dir /etc/openvpn/ccd' >> server.conf
    mkdir -p /etc/openvpn/ccd ; echo 'ifconfig-push 10.8.0.10 255.255.255.0' > /etc/openvpn/ccd/client1
    # C2 full tunnel + DNS (server.conf)
    #   push "redirect-gateway def1"
    #   push "dhcp-option DNS 10.8.0.1"
    # C3 tls-crypt
    openvpn --genkey secret ta.key      # copy to both; add: tls-crypt ta.key
    # C4 static-key p2p
    openvpn --genkey secret static.key
    #  server: dev tun; ifconfig 10.9.0.1 10.9.0.2; secret static.key
    #  client: dev tun; ifconfig 10.9.0.2 10.9.0.1; secret static.key; remote 198.51.100.1
    

Full configs → Appendix C.

* * *

## 4\. Scenario D — Chaos! VPN troubleshooting (IPSec + SSL)

### 🎯 The Scenario

**Troubleshooting challenge.** Instructor ek (ya zyada) fault inject karega IPSec ya OpenVPN setup mein. Candidate diagnose karke fix kare aur **root cause** bole.

Possible faults (candidate ko nahi pata kaunsa):

  * **IPSec:** PSK mismatch; IKE/ESP **proposal (cipher/DH) mismatch** ; **traffic-selector** mismatch (subnets); IDs galat; firewall ne UDP 500/4500 ya ESP (proto 50) block kiya; ek side ka conn load nahi hua.
  * **OpenVPN:** client cert galat CA se / **expired** ; wrong `remote` IP/port/proto (udp vs tcp); **tls-crypt/tls-auth mismatch** ; cipher mismatch; UDP 1194 firewall block; `remote-cert-tls` mismatch; missing pushed route / no `ip_forward` (LAN reachable nahi); time skew (cert "not yet valid").



> Setup: candidate ko known-good VPN do; instructor `inject-fault.sh` (Appendix Z) chalata hai. Candidate fix + verify.

### 📋 Requirements (candidate)

  1. **Symptom** describe karo: handshake hi nahi hota? ya tunnel up par traffic nahi? ya sirf LAN-behind reachable nahi?
  2. **Layered diagnose:** transport reachable? (underlay ping, port open) → handshake/negotiation (logs) → SA/route installed? → data path (MTU/forwarding).
  3. **Root cause** \+ minimal fix.
  4. **Verify:** relevant ping + `swanctl --list-sas` / OpenVPN "Initialization Sequence Completed" + `tcpdump`.



### 💡 Hints (methodology)

**Hint 1 — VPN troubleshooting mindset**

  * **Logs sach bolte hain.** IPSec: `journalctl -u strongswan -f` (look for "no proposal chosen", "AUTHENTICATION_FAILED", "TS_UNACCEPTABLE"). OpenVPN: server/client console/`verb 4` ("TLS handshake failed", "VERIFY ERROR", "AUTH_FAILED", "cipher").
  * **Transport pehle:** kya peer ka underlay IP reachable hai? Kya **port/proto khula** hai? (`tcpdump` on underlay — IKE/ESP/1194 ja-aa raha hai?) Agar packets ek-tarfa hain → firewall.
  * **"No handshake" vs "handshake ok but no traffic"** alag classes hain: 
    * No handshake → auth (PSK/cert), proposal/cipher, port/proto, time skew.
    * Handshake ok but no data → traffic selectors (IPSec), pushed routes / `ip_forward` / NAT (OpenVPN), MTU.
  * **MTU:** small ping ok, bada fail → tunnel MTU/`mssfix`.

**Hint 2 — Symptom → kahaan dekhna hai**

Symptom| Pehle yeh check karo  
---|---  
IPSec IKE SA nahi banta| PSK same? IDs match? `journalctl` "no proposal"/"AUTH_FAILED"; UDP 500/4500 open?  
IPSec IKE up, CHILD nahi| **traffic selectors** mismatch (subnets), `esp_proposals` overlap?  
IPSec up par ping fail| ESP (proto 50) firewall? route/policy? `ip xfrm policy`; MTU  
OpenVPN "TLS handshake failed"| reachability/port/proto; `tls-crypt` mismatch; both started?  
OpenVPN "VERIFY ERROR"/"CA"| client cert from wrong CA / expired; `remote-cert-tls`  
OpenVPN connects, no LAN access| server `ip_forward`/NAT? pushed route? client route table  
OpenVPN "AUTH_FAILED"| auth-user-pass / cert issue  
Cert "not yet valid"/"expired"| **clock/time skew** on either end  
Big transfer stalls| MTU / add `mssfix`/`tun-mtu`  
  
**Hint 3 — Diagnostic command toolbox**
    
    
    # Transport / reachability
    ping -c2 198.51.100.2
    tcpdump -ni <ul> 'udp port 500 or udp port 4500 or esp'   # IPSec
    tcpdump -ni <ul> 'udp port 1194'                          # OpenVPN
    
    # IPSec (strongSwan)
    swanctl --list-conns ; swanctl --list-sas
    ip xfrm state ; ip xfrm policy
    journalctl -u strongswan -e        # "no proposal chosen", "TS_UNACCEPTABLE", "AUTH"
    
    # OpenVPN
    openvpn --config server.conf       # watch console (or verb 4)
    # look for: Initialization Sequence Completed / TLS Error / VERIFY ERROR / AUTH_FAILED
    cat openvpn-status.log             # connected clients
    ip addr show tun0 ; ip route       # got VPN IP? routes?
    cat /proc/sys/net/ipv4/ip_forward  # server forwarding for LAN access
    date                               # time skew kills certs
    

Fault-specific fixes → Appendix D (spoilers). Pehle khud dhoondo!

* * *

## 5\. Appendix: Sample Configs & Solution Sketches (spoilers!)

> ⚠️ Pehle khud karo. Yeh complete sample server/client configs hain.

**Appendix A — IPSec site-to-site (strongSwan swanctl) + road-warrior note**

**gwA`/etc/swanctl/swanctl.conf`:**
    
    
    connections {
        s2s {
            version = 2
            local_addrs  = 198.51.100.1
            remote_addrs = 198.51.100.2
            local  { auth = psk ; id = gwA }
            remote { auth = psk ; id = gwB }
            proposals = aes256-sha256-modp2048
            children {
                net-net {
                    local_ts  = 10.10.1.0/24
                    remote_ts = 10.10.2.0/24
                    esp_proposals = aes256-sha256-modp2048
                    start_action = trap
                    dpd_action = restart
                }
            }
        }
    }
    secrets {
        ike-1 { id-1 = gwA ; id-2 = gwB ; secret = "SuperSecretLabKey123" }
    }
    

**gwB:** same file with `local_addrs=198.51.100.2`, `remote_addrs=198.51.100.1`, local id `gwB`, remote id `gwA`, and `local_ts=10.10.2.0/24 ; remote_ts=10.10.1.0/24`.

**Bring up & verify (both):**
    
    
    systemctl enable --now strongswan
    swanctl --load-all
    swanctl --initiate --child net-net       # from gwA
    swanctl --list-sas                        # IKE ESTABLISHED, CHILD INSTALLED
    ip xfrm state ; ip xfrm policy
    # data: hostA ping 10.10.2.x ; tcpdump -ni <ul> esp
    

**Legacy alternative** (`/etc/ipsec.conf` \+ `/etc/ipsec.secrets`):
    
    
    # ipsec.conf
    conn s2s
      keyexchange=ikev2
      authby=secret
      left=198.51.100.1  ; leftid=@gwA  ; leftsubnet=10.10.1.0/24
      right=198.51.100.2 ; rightid=@gwB ; rightsubnet=10.10.2.0/24
      ike=aes256-sha256-modp2048 ; esp=aes256-sha256
      auto=start
    # ipsec.secrets
    @gwA @gwB : PSK "SuperSecretLabKey123"
    # control: ipsec restart ; ipsec up s2s ; ipsec statusall
    

**Road-warrior (remote access) note:** gateway side add a `pools { vpn-pool { addrs = 10.20.0.0/24 } }`, child `local_ts=0.0.0.0/0`, remote `auth = eap-mschapv2` (or pubkey), and `rightsourceip=%vpn-pool` (legacy) so roaming clients get a virtual IP. Client uses strongSwan/native IKEv2 with the same PSK/EAP creds.

**Appendix B — OpenVPN server.conf + client.ovpn (PKI/tun)**

**PKI:**
    
    
    make-cadir ~/ovpn-ca && cd ~/ovpn-ca
    ./easyrsa init-pki
    ./easyrsa build-ca nopass
    ./easyrsa gen-req server nopass ; ./easyrsa sign-req server server
    ./easyrsa gen-req client1 nopass ; ./easyrsa sign-req client client1
    ./easyrsa gen-dh
    # files: pki/ca.crt, pki/issued/server.crt, pki/private/server.key,
    #        pki/issued/client1.crt, pki/private/client1.key, pki/dh.pem
    

**`/etc/openvpn/server.conf`:**
    
    
    port 1194
    proto udp
    dev tun
    topology subnet
    ca   ca.crt
    cert server.crt
    key  server.key
    dh   dh.pem
    server 10.8.0.0 255.255.255.0
    push "route 10.10.1.0 255.255.255.0"
    keepalive 10 60
    cipher AES-256-GCM
    data-ciphers AES-256-GCM:AES-128-GCM
    persist-key
    persist-tun
    status openvpn-status.log
    verb 3
    

**`client1.ovpn`:**
    
    
    client
    dev tun
    proto udp
    remote 198.51.100.1 1194
    resolv-retry infinite
    nobind
    ca   ca.crt
    cert client1.crt
    key  client1.key
    remote-cert-tls server
    cipher AES-256-GCM
    verb 3
    

**Run & verify:**
    
    
    sysctl -w net.ipv4.ip_forward=1
    # (for LAN-A access from clients) NAT: iptables -t nat -A POSTROUTING -s 10.8.0.0/24 -o <lan-if> -j MASQUERADE
    openvpn --config /etc/openvpn/server.conf          # or: ip netns exec srv openvpn --config server.conf
    openvpn --config client1.ovpn                       # client side
    # expect: "Initialization Sequence Completed"
    ip addr show tun0 ; ping 10.8.0.1 ; tcpdump -ni <ul> udp port 1194
    

**Appendix C — OpenVPN variations**
    
    
    # C1 multi-client + fixed IP (CCD)
    #   server.conf:  client-config-dir /etc/openvpn/ccd
    mkdir -p /etc/openvpn/ccd
    echo 'ifconfig-push 10.8.0.10 255.255.255.0' > /etc/openvpn/ccd/client1
    ./easyrsa gen-req client2 nopass ; ./easyrsa sign-req client client2   # second client.ovpn
    
    # C2 full-tunnel + DNS (server.conf)
    push "redirect-gateway def1"
    push "dhcp-option DNS 10.8.0.1"
    
    # C3 tls-crypt (harden control channel)
    openvpn --genkey secret ta.key          # copy to server + clients
    #   add to BOTH server.conf and client.ovpn:   tls-crypt ta.key
    
    # C4 static-key p2p (no PKI) + tap note
    openvpn --genkey secret static.key
    #  server:  dev tun ; ifconfig 10.9.0.1 10.9.0.2 ; secret static.key
    #  client:  dev tun ; ifconfig 10.9.0.2 10.9.0.1 ; secret static.key ; remote 198.51.100.1
    #  tap (bridged L2): dev tap  + add tap0 to a LAN bridge on the server (ip link set tap0 master br-lan)
    

**Appendix D — Chaos faults: symptom → cause → fix**

Fault| Symptom| Root cause| Fix  
---|---|---|---  
IPSec PSK mismatch| IKE fails, "AUTHENTICATION_FAILED"| secret differs| same PSK both ends; `swanctl --load-all`  
IKE proposal mismatch| "no proposal chosen"| cipher/DH no overlap| align `proposals`/`esp_proposals`  
Traffic selector mismatch| IKE up, CHILD fails "TS_UNACCEPTABLE"| subnets not mirrored| fix local_ts/remote_ts both ends  
ESP/UDP500 blocked| IKE/ping fail, one-way packets| firewall| allow udp 500/4500 + proto 50  
conn not loaded one side| only one side initiates| forgot `swanctl --load-all`| load on both  
OpenVPN wrong remote/port| "TLS handshake failed"/timeout| unreachable endpoint| fix `remote <ip> <port>`/proto  
tls-crypt mismatch| handshake fails silently| ta.key differs/missing| same ta.key both, or remove both  
client cert wrong CA/expired| "VERIFY ERROR"/"CA signature"| bad/expired cert| reissue from correct CA  
cipher mismatch| negotiation error| data-ciphers differ| align `cipher`/`data-ciphers`  
1194 blocked| client timeout| firewall| allow udp/tcp 1194  
no ip_forward/NAT| VPN up, LAN-A unreachable| routing/forwarding| `ip_forward=1` \+ MASQUERADE/route  
time skew| "certificate is not yet valid"| clock wrong| fix date/NTP  
MTU| small ok, big stalls| tunnel overhead| `mssfix`/`tun-mtu`; IPSec lower MTU  
  
**Tell-tales:** _AUTH_FAILED/VERIFY ERROR_ = auth/cert; _no proposal/cipher_ = crypto mismatch; _TS_UNACCEPTABLE_ = subnets; _one-way packets_ = firewall; _handshake ok but no LAN_ = forwarding/route/NAT; _cert not yet valid_ = clock; _small ok big fail_ = MTU.

* * *

## 6\. Appendix Z: Instructor Fault-Injection & Reset

> Instructor ke liye. Paths apne setup ke hisaab se adjust karo (configs `/etc/...`).

### Z.1 — Reset (known-good)
    
    
    #!/usr/bin/env bash
    # reset: restore good configs from backups, reload, restart
    sudo cp /etc/swanctl/swanctl.conf.good /etc/swanctl/swanctl.conf 2>/dev/null || true
    sudo systemctl restart strongswan ; sudo swanctl --load-all 2>/dev/null || true
    sudo cp /etc/openvpn/server.conf.good /etc/openvpn/server.conf 2>/dev/null || true
    sudo pkill openvpn 2>/dev/null || true
    # (flush any fault firewall rules)
    sudo iptables -F ; sudo iptables -t nat -F
    echo "Reset done. Restart server/client and verify."
    

### Z.2 — Random fault injector
    
    
    #!/usr/bin/env bash
    # inject-fault.sh — picks ONE fault. Don't reveal.  (assumes good configs loaded)
    F=$(( (RANDOM % 10) + 1 ))
    case $F in
     1) sudo sed -i 's/SuperSecretLabKey123/WRONGKEY/' /etc/swanctl/swanctl.conf; sudo swanctl --load-all ;;   # IPSec PSK
     2) sudo sed -i 's/aes256-sha256-modp2048/aes128-sha1-modp1024/' /etc/swanctl/swanctl.conf; sudo swanctl --load-all ;; # proposal mismatch (one side)
     3) sudo sed -i 's#10.10.2.0/24#10.10.99.0/24#' /etc/swanctl/swanctl.conf; sudo swanctl --load-all ;;      # TS mismatch
     4) sudo iptables -A INPUT -p udp --dport 500 -j DROP ; sudo iptables -A INPUT -p esp -j DROP ;;           # block IKE/ESP
     5) sudo sed -i 's/^remote 198.51.100.1 1194/remote 198.51.100.1 1195/' client1.ovpn ;;                    # OVPN wrong port
     6) sudo sed -i '/tls-crypt/d' client1.ovpn ;;                                                             # OVPN tls-crypt removed
     7) sudo sed -i 's/AES-256-GCM/AES-128-CBC/' client1.ovpn ;;                                               # cipher mismatch
     8) sudo iptables -A INPUT -p udp --dport 1194 -j DROP ;;                                                  # block OpenVPN
     9) sudo sysctl -w net.ipv4.ip_forward=0 ;;                                                                # no forwarding (LAN unreachable)
     10) sudo date -s "2019-01-01" ;;                                                                          # time skew (cert invalid)
    esac
    echo "Fault injected. Candidate: diagnose & fix. (instructor note: #$F)"
    

### Z.3 — Quick verify
    
    
    sudo swanctl --list-sas                       # IPSec: ESTABLISHED/INSTALLED?
    # (hostA) ping LAN-B
    openvpn --config client1.ovpn                 # expect: Initialization Sequence Completed
    

* * *

## 7\. Reference Links

> Offline-likha hai — links verify kar lein.

  * strongSwan docs — https://docs.strongswan.org/
  * strongSwan swanctl.conf — https://docs.strongswan.org/docs/5.9/swanctl/swanctlConf.html
  * strongSwan site-to-site example — https://docs.strongswan.org/docs/5.9/howtos/forwarding.html
  * Libreswan (IPSec alternative) — https://libreswan.org/wiki/Main_Page
  * IPSec/IKE basics (RFC 7296, IKEv2) — https://datatracker.ietf.org/doc/html/rfc7296
  * OpenVPN community docs — https://openvpn.net/community-resources/
  * OpenVPN reference manual — https://openvpn.net/community-resources/reference-manual-for-openvpn-2-6/
  * OpenVPN HOWTO — https://openvpn.net/community-resources/how-to/
  * easy-rsa — https://github.com/OpenVPN/easy-rsa
  * OpenConnect / ocserv (AnyConnect-style SSL VPN) — https://ocserv.openconnect-vpn.net/
  * `ip-xfrm` (kernel IPSec) — https://man7.org/linux/man-pages/man8/ip-xfrm.8.html



* * *

_IPSec = kernel ESP + IKE (proposals/PSK/traffic-selectors match karne chahiye). SSL/OpenVPN = TLS + certs (CA/cipher/tls-crypt match). Dono mein firewall (UDP 500/4500/ESP ya 1194) aur MTU sabse common silent killers hain. Troubleshoot: transport → handshake (logs!) → SA/route → data path. Keyboard par karo. 🔐🛠️_
