# Tunnels/Overlays (GRE · VXLAN · WireGuard) + DNS/DHCP Services Lab — Scenario & Hints Edition (Hinglish)

> Series ka agla lab: do bade topics ek saath — **(1) tunnels & overlays** (GRE, VXLAN, WireGuard) aur **(2) DNS/DHCP services** (dnsmasq) — plus ek **chaos troubleshooting** challenge dono ke faults ke saath.
> 
> Format wahi: 🎯 scenario → 📋 requirements → ✅ success criteria → 💡 progressive hints (collapsible). End mein **Appendix: Solution Sketches** \+ **instructor fault-injection scripts**. Pehle khud try karo, atko to hint kholo. Sab **stock kernel** \+ standard packages par.

* * *

## Table of Contents

  0. Setup, Topology & Tools
  1. Scenario A — GRE tunnel (L3 point-to-point)
  2. Scenario B — VXLAN overlay (L2 over L3)
  3. Scenario C — WireGuard (encrypted L3 tunnel)
  4. Scenario D — DHCP server (dnsmasq)
  5. Scenario E — DNS server (caching/forwarding + local records)
  6. Scenario F — Chaos! Troubleshooting (tunnels + DNS/DHCP)
  7. Appendix: Solution Sketches (spoilers!)
  8. Appendix Z: Instructor Fault-Injection & Reset Scripts
  9. Reference Links



* * *

## 0\. Setup, Topology & Tools

Do alag topologies — ek **underlay** (tunnels ke liye), ek **LAN** (DNS/DHCP ke liye). Dono namespaces se ban jaate hain.

### Topology 1 — "WAN underlay" (tunnels A/B/C ke liye)

Do "sites" ek shared underlay (jaise internet/WAN) se jude. Underlay = ek bridge `br-underlay` jis par dono sites ke veth ends lagे hain.
    
    
       [ siteA ]                         [ siteB ]
       underlay: 198.51.100.1/24         underlay: 198.51.100.2/24
            \___ veth ___ [ br-underlay (root ns) ] ___ veth ___/
    
       Iske UPAR hum tunnel banate hain:
         GRE      : inner 10.99.0.0/30        (L3 p2p)
         VXLAN    : tenant 10.0.10.0/24       (L2 overlay, VNI 10)
         WireGuard: wg 10.77.0.0/24           (encrypted L3)
    

**Underlay setup script:**
    
    
    #!/usr/bin/env bash
    set -e
    sudo ip link add br-underlay type bridge 2>/dev/null || true
    sudo ip link set br-underlay up
    for s in A B; do
      ns="site$s"
      sudo ip netns add $ns 2>/dev/null || true
      sudo ip link add ${s}-ul type veth peer name ${s}-br
      sudo ip link set ${s}-ul netns $ns
      sudo ip link set ${s}-br master br-underlay
      sudo ip link set ${s}-br up
    done
    sudo ip netns exec siteA sh -c 'ip addr add 198.51.100.1/24 dev A-ul; ip link set A-ul up; ip link set lo up'
    sudo ip netns exec siteB sh -c 'ip addr add 198.51.100.2/24 dev B-ul; ip link set B-ul up; ip link set lo up'
    echo "Underlay ready. Test: sudo ip netns exec siteA ping -c2 198.51.100.2"
    

### Topology 2 — "LAN" (DHCP/DNS D/E ke liye)

Ek L2 segment (`br-lan`) par ek **server** (dnsmasq) aur ek **client**.
    
    
       [ srv 192.168.100.1/24 ] --veth-- [ br-lan ] --veth-- [ client (DHCP se IP) ]
    

**LAN setup script:**
    
    
    #!/usr/bin/env bash
    set -e
    sudo ip link add br-lan type bridge 2>/dev/null || true ; sudo ip link set br-lan up
    for n in srv client; do sudo ip netns add $n 2>/dev/null || true; done
    # srv
    sudo ip link add s-lan type veth peer name s-br
    sudo ip link set s-lan netns srv ; sudo ip link set s-br master br-lan ; sudo ip link set s-br up
    sudo ip netns exec srv sh -c 'ip addr add 192.168.100.1/24 dev s-lan; ip link set s-lan up; ip link set lo up'
    # client (NO static IP — DHCP dega)
    sudo ip link add c-lan type veth peer name c-br
    sudo ip link set c-lan netns client ; sudo ip link set c-br master br-lan ; sudo ip link set c-br up
    sudo ip netns exec client sh -c 'ip link set c-lan up; ip link set lo up'
    echo "LAN ready."
    

### Tools
    
    
    # Ubuntu
    sudo apt install -y iproute2 wireguard-tools dnsmasq dnsutils tcpdump isc-dhcp-client
    # Rocky
    sudo dnf install -y iproute wireguard-tools dnsmasq bind-utils tcpdump dhcp-client
    

Tool| Kaam  
---|---  
`ip tunnel` / `ip link ... type gre`| GRE tunnel  
`ip link ... type vxlan` \+ `bridge fdb`| VXLAN overlay + remote VTEP  
`wg` / `wg-quick`| WireGuard keys + peers  
`dnsmasq`| lightweight DHCP **+** DNS (forwarder + local records)  
`dig` / `nslookup`| DNS testing  
`dhclient` / `dhcpcd`| DHCP client  
`tcpdump`| dekho encapsulation (proto gre / udp 4789 / udp 51820 / port 53/67)  
  
### ⚠️ MTU — tunnels ka #1 gotcha (yaad rakho!)

Har tunnel encapsulation **overhead** add karta hai, isliye inner MTU **kam** karni padti hai warna bade packets silently atak jaate hain (small ping chalega, bada transfer nahi):

  * **GRE:** ~24 bytes overhead → inner MTU ~1476
  * **VXLAN:** ~50 bytes → inner MTU ~1450
  * **WireGuard:** ~60–80 bytes → MTU ~1420 (wg-quick auto-set karta hai)



* * *

## 1\. Scenario A — GRE tunnel (L3 point-to-point)

### 🎯 The Scenario

SiteA aur SiteB ke beech ek **GRE tunnel** banao (underlay ke upar). Tunnel ke andar ek chhota /30 network ho, aur dono sites ek dusre ke "inner" IP ko tunnel ke through ping kar sakein. Bonus: ek "LAN behind site" subnet ko tunnel ke through route karo.

### 📋 Requirements

  1. `gre1` interface dono sites par, `local`/`remote` = underlay IPs.
  2. Inner addressing: siteA `10.99.0.1/30`, siteB `10.99.0.2/30`.
  3. `siteA → ping 10.99.0.2` works (traffic GRE mein encapsulated).
  4. **Bonus:** siteB ke peeche ek subnet (e.g. `10.0.20.0/24`) ko siteA se tunnel ke through route karo.



### ✅ Success Criteria

  * `ip -d link show gre1` → kind gre, local/remote dikhein.
  * `siteA ping 10.99.0.2` ✅.
  * `tcpdump -ni A-ul proto gre` par encapsulated packets dikhein (outer = underlay IPs, proto 47).



### 💡 Hints

**Hint 1 — Soch**

  * GRE ek **L3 point-to-point** tunnel hai: do endpoints (local/remote underlay IPs) ke beech ek virtual link, jiske andar aap apna IP subnet daalte ho.
  * GRE **encrypt nahi** karta — sirf encapsulate. Outer packet IP protocol **47** use karta hai (TCP/UDP nahi).
  * Inner subnet ke liye ek chhota /30 kaafi hai (do usable IPs).

**Hint 2 — Toolbox**

  * Module: `modprobe ip_gre`.
  * Create (modern): `ip link add gre1 type gre local <my-ul> remote <peer-ul> ttl 255` — ya classic `ip tunnel add gre1 mode gre local ... remote ...`.
  * Inner IP + up: `ip addr add 10.99.0.1/30 dev gre1` ; `ip link set gre1 up`.
  * Route a remote subnet: `ip route add 10.0.20.0/24 dev gre1` (ya `via 10.99.0.2`).
  * Namespaces: har command `ip netns exec siteX ...`.
  * Verify: `ip -d link show gre1`, `tcpdump -ni A-ul proto gre`.
  * MTU: agar bada transfer atke → `ip link set gre1 mtu 1476`.

**Hint 3 — Skeleton**
    
    
    modprobe ip_gre
    # siteA
    ip netns exec siteA ip link add gre1 type gre local 198.51.100.1 remote 198.51.100.2 ttl 255
    ip netns exec siteA ip addr add 10.99.0.1/30 dev gre1 ; ip netns exec siteA ip link set gre1 up
    # siteB (mirror)
    ip netns exec siteB ip link add gre1 type gre local 198.51.100.2 remote 198.51.100.1 ttl 255
    ip netns exec siteB ip addr add 10.99.0.2/30 dev gre1 ; ip netns exec siteB ip link set gre1 up
    # test
    ip netns exec siteA ping -c3 10.99.0.2
    ip netns exec siteA tcpdump -ni A-ul proto gre   # (another terminal while pinging)
    

Details → Appendix A.

* * *

## 2\. Scenario B — VXLAN overlay (L2 over L3)

### 🎯 The Scenario

Ab **L2 overlay** : do sites jo alag underlay subnets par hain, unke "tenants" ko ek hi **Layer-2 segment** (same subnet `10.0.10.0/24`) mein dikhao — jaise dono ek hi switch par hon. Yeh **VXLAN** karega (VNI 10, UDP 4789), encapsulation underlay ke upar. Hum **unicast/static FDB** approach use karenge (multicast ki zaroorat nahi).

### 📋 Requirements

  1. Har site par ek `vxlan10` device (VNI **10** , `dstport 4789`, `local <underlay-ip>`, `dev <underlay-if>`).
  2. Static remote VTEP: flood entry remote site ke underlay IP par.
  3. Tenant IP same subnet mein: siteA `10.0.10.1/24`, siteB `10.0.10.2/24` (vxlan device par ya ek tenant bridge par).
  4. `siteA → ping 10.0.10.2` overlay ke through chale.



### ✅ Success Criteria

  * `ip -d link show vxlan10` → vxlan, id 10, dstport 4789.
  * `bridge fdb show dev vxlan10` mein remote VTEP entry.
  * `siteA ping 10.0.10.2` ✅.
  * `tcpdump -ni A-ul udp port 4789` par encapsulated frames dikhein.



### 💡 Hints

**Hint 1 — Soch**

  * VXLAN **Ethernet frames ko UDP mein wrap** karke underlay par bhejta hai (MAC-in-UDP) — isliye do alag L3 sites ek hi L2 segment jaise feel karte hain. Har endpoint ek **VTEP** hai.
  * **VNI (VXLAN Network Identifier)** segment ko identify karta hai — dono ends par **same VNI** hona zaroori (mismatch = silence).
  * "Remote MAC kahaan hai" — yeh **FDB** batata hai. Bina dynamic learning/multicast ke, hum ek **all-zeros flood entry** daal kar remote VTEP ka underlay IP point kar dete hain.
  * Underlay par **UDP 4789** khula hona chahiye (firewall block = fail).

**Hint 2 — Toolbox**

  * Module: `modprobe vxlan`.
  * Create: `ip link add vxlan10 type vxlan id 10 dstport 4789 local <my-ul> dev <ul-if> nolearning`.
  * Static flood to remote VTEP: `bridge fdb append 00:00:00:00:00:00 dev vxlan10 dst <peer-ul>`.
  * Tenant IP (simple): `ip addr add 10.0.10.1/24 dev vxlan10` ; `ip link set vxlan10 up`. (Real world mein vxlan ko ek bridge ka port banate hain jisme tenant VMs lagti hain — lab mein IP seedhe vxlan par bhi chalega.)
  * Verify: `bridge fdb show dev vxlan10`, `tcpdump -ni <ul-if> udp port 4789`.
  * MTU: `ip link set vxlan10 mtu 1450` agar bada transfer atke.

**Hint 3 — Skeleton**
    
    
    modprobe vxlan
    # siteA
    ip netns exec siteA ip link add vxlan10 type vxlan id 10 dstport 4789 local 198.51.100.1 dev A-ul nolearning
    ip netns exec siteA bridge fdb append 00:00:00:00:00:00 dev vxlan10 dst 198.51.100.2
    ip netns exec siteA ip addr add 10.0.10.1/24 dev vxlan10 ; ip netns exec siteA ip link set vxlan10 up
    # siteB (mirror; local/dst swapped)
    ip netns exec siteB ip link add vxlan10 type vxlan id 10 dstport 4789 local 198.51.100.2 dev B-ul nolearning
    ip netns exec siteB bridge fdb append 00:00:00:00:00:00 dev vxlan10 dst 198.51.100.1
    ip netns exec siteB ip addr add 10.0.10.2/24 dev vxlan10 ; ip netns exec siteB ip link set vxlan10 up
    # test
    ip netns exec siteA ping -c3 10.0.10.2
    ip netns exec siteA tcpdump -ni A-ul udp port 4789
    

Details → Appendix B.

* * *

## 3\. Scenario C — WireGuard (encrypted L3 tunnel)

### 🎯 The Scenario

GRE/VXLAN encrypt nahi karte. Ab ek **WireGuard** tunnel banao jo modern, fast aur **encrypted** L3 VPN hai. Dono sites apne key-pairs generate karein, ek dusre ko peer banayein, aur `wg` subnet (`10.77.0.0/24`) par encrypted ping chale.

### 📋 Requirements

  1. Har site: `wg0` interface + private/public key pair.
  2. Listen port (e.g. 51820), peer ka **public key** , **endpoint** (peer underlay IP:port), aur **allowed-ips**.
  3. wg IPs: siteA `10.77.0.1/24`, siteB `10.77.0.2/24`.
  4. `siteA → ping 10.77.0.2` chale; `wg show` par handshake/transfer dikhe.



### ✅ Success Criteria

  * `wg show wg0` → peer, latest handshake (non-zero), rx/tx bytes badhte hue.
  * `siteA ping 10.77.0.2` ✅ (encrypted).
  * `tcpdump -ni A-ul udp port 51820` par sirf **encrypted UDP** dikhe (payload readable nahi).



### 💡 Hints

**Hint 1 — Soch**

  * WireGuard **public-key crypto** par chalta hai: har peer ka ek private + public key. Aap **apna private key** apne interface ko dete ho, aur **peer ka public key** \+ uska **endpoint** configure karte ho.
  * **`allowed-ips`** dono kaam karta hai: (a) routing — kaunse IPs is peer ke through jaayein, (b) crypto-routing — peer se sirf inhi source IPs accept karo. Agar yeh galat/zyada-narrow ho to traffic "drop" ho jaata hai. Yeh #1 WG mistake hai.
  * Handshake initiate tab hota hai jab traffic bhejo; ek end ka **endpoint** set hona zaroori hai (दूसरा learn kar lega).
  * Firewall par **UDP listen-port** khula ho.

**Hint 2 — Toolbox**

  * Keys: `wg genkey | tee priv.key | wg pubkey > pub.key` (har site ke liye alag).
  * Interface: `ip link add wg0 type wireguard` (namespace ke andar) → `ip addr add 10.77.0.1/24 dev wg0` → `ip link set wg0 up`.
  * Configure: `wg set wg0 private-key ./priv.key listen-port 51820`.
  * Add peer: `wg set wg0 peer <PEER_PUBKEY> endpoint <peer-ul>:51820 allowed-ips 10.77.0.2/32`.
  * Inspect: `wg show`, `wg show wg0 latest-handshakes`.
  * Capture: `tcpdump -ni A-ul udp port 51820`.
  * (Alternative: `wg-quick up <conf>` ek config file se sab karta hai + MTU/routes auto.)

**Hint 3 — Skeleton**
    
    
    # generate keys (do this for A and B)
    wg genkey | tee A.priv | wg pubkey > A.pub
    wg genkey | tee B.priv | wg pubkey > B.pub
    
    # siteA
    ip netns exec siteA ip link add wg0 type wireguard
    ip netns exec siteA ip addr add 10.77.0.1/24 dev wg0
    ip netns exec siteA wg set wg0 private-key ./A.priv listen-port 51820 \
         peer $(cat B.pub) endpoint 198.51.100.2:51820 allowed-ips 10.77.0.2/32
    ip netns exec siteA ip link set wg0 up
    
    # siteB (mirror)
    ip netns exec siteB ip link add wg0 type wireguard
    ip netns exec siteB ip addr add 10.77.0.2/24 dev wg0
    ip netns exec siteB wg set wg0 private-key ./B.priv listen-port 51820 \
         peer $(cat A.pub) endpoint 198.51.100.1:51820 allowed-ips 10.77.0.1/32
    ip netns exec siteB ip link set wg0 up
    
    # test
    ip netns exec siteA ping -c3 10.77.0.2
    ip netns exec siteA wg show wg0
    

Details → Appendix C.

* * *

## 4\. Scenario D — DHCP server (dnsmasq)

### 🎯 The Scenario

LAN topology (`br-lan`) par ek **DHCP server** chalao (dnsmasq) jo clients ko automatically IP, gateway, aur DNS de. Client `dhclient`/`dhcpcd` se lease maange aur IP mile.

### 📋 Requirements

  1. `srv` namespace par dnsmasq, interface `s-lan` (192.168.100.1).
  2. DHCP range e.g. `192.168.100.50–150`, lease time, gateway = `.1`, DNS = `.1`, domain `lab.local`.
  3. `client` namespace DHCP se IP le (range ke andar).
  4. Lease verify (server side + client side).



### ✅ Success Criteria

  * Client ko `192.168.100.50–150` ke andar IP mile (`ip addr`).
  * Client ko default route + DNS mile (`ip route`, `/etc/resolv.conf` ya dhcp output).
  * Server lease list mein client dikhe (`/var/lib/misc/dnsmasq.leases` ya log).



### 💡 Hints

**Hint 1 — Soch**

  * DHCP ek **request/offer** dance hai (DORA: Discover → Offer → Request → Ack), UDP ports **67 (server)** aur **68 (client)**. Yeh **broadcast** par chalti hai, isliye client aur server **same L2 segment** par hone chahiye (ya relay chahiye).
  * dnsmasq ek hi process mein DHCP + DNS dono deta hai. Aap use ek interface par bind karte ho aur ek **dhcp-range** dete ho.
  * Namespace mein dnsmasq chalाo — woh us namespace ke interface par hi serve karega.

**Hint 2 — Toolbox**

  * Config (file `/tmp/dnsmasq-lab.conf`): `interface=s-lan`, `bind-interfaces`, `dhcp-range=192.168.100.50,192.168.100.150,12h`, `dhcp-option=3,192.168.100.1` (gateway), `dhcp-option=6,192.168.100.1` (DNS), `domain=lab.local`.
  * Run (foreground, debug): `ip netns exec srv dnsmasq -d -C /tmp/dnsmasq-lab.conf`.
  * Client lease: `ip netns exec client dhclient -v c-lan` (Ubuntu) ya `ip netns exec client dhcpcd c-lan` (Rocky).
  * Verify: client `ip addr show c-lan`; server leases file ya `-d` log; `tcpdump -ni s-lan port 67 or port 68`.
  * Firewall: agar koi firewall ho to UDP 67/68 allow.

**Hint 3 — Skeleton**
    
    
    cat > /tmp/dnsmasq-lab.conf <<'EOF'
    interface=s-lan
    bind-interfaces
    dhcp-range=192.168.100.50,192.168.100.150,12h
    dhcp-option=3,192.168.100.1
    dhcp-option=6,192.168.100.1
    domain=lab.local
    EOF
    ip netns exec srv dnsmasq -d -C /tmp/dnsmasq-lab.conf     # foreground (one terminal)
    # client (another terminal)
    ip netns exec client dhclient -v c-lan
    ip netns exec client ip addr show c-lan                   # got 192.168.100.x?
    ip netns exec client ip route                             # default via .1?
    

Details → Appendix D.

* * *

## 5\. Scenario E — DNS server (caching/forwarding + local records)

### 🎯 The Scenario

Same dnsmasq ko ek **DNS resolver** banao jo: (a) **local records** serve kare (e.g. `web.lab.local → 192.168.100.10`), aur (b) baaki queries ko **upstream** (e.g. `1.1.1.1`) forward kare (caching ke saath). Client in dono ko resolve kar paaye.

> **Note:** dnsmasq forwarding + local records ke liye simplest hai. **Authoritative zones** (apna domain "own" karna, NS/SOA/zone files) ke liye **BIND9** ya **NSD/Unbound** use hota hai — Scenario ke end mein note diya hai. Lab mein dnsmasq se concept clear ho jaayega.

### 📋 Requirements

  1. dnsmasq par ek local record: `web.lab.local → 192.168.100.10`.
  2. Upstream forwarder configure (e.g. `server=1.1.1.1`).
  3. Client `web.lab.local` (local) aur ek public name dono resolve kare.
  4. **Bonus:** caching verify (doosri query fast / log mein cached).



### ✅ Success Criteria

  * `dig @192.168.100.1 web.lab.local` → `192.168.100.10`.
  * `dig @192.168.100.1 example.com` → upstream se valid answer (agar network ho).
  * dnsmasq log mein query/forward/cached lines.



### 💡 Hints

**Hint 1 — Soch**

  * DNS port **53** (UDP zyada, TCP bade answers ke liye). Resolver do kaam karta hai: jo records use pata hain woh **khud** deta hai (local/authoritative), baaki **forward** karta hai upstream ko aur answer **cache** karta hai.
  * dnsmasq mein local A-record `address=/name/ip` ya `host-record=` se aata hai; upstream `server=` se.
  * Client ko pata hona chahiye ki resolver kaun hai — `/etc/resolv.conf` ya DHCP option 6 (jo Scenario D mein already `.1` set kiya).

**Hint 2 — Toolbox**

  * Config add karo (same `/tmp/dnsmasq-lab.conf` mein): `address=/web.lab.local/192.168.100.10`, `server=1.1.1.1`, `domain-needed`, `bogus-priv`, `log-queries`, `cache-size=1000`.
  * Restart dnsmasq (Ctrl-C + dobara, ya `-d` foreground).
  * Test: `dig @192.168.100.1 web.lab.local +short`, `nslookup web.lab.local 192.168.100.1`.
  * Cache observe: `log-queries` ON + `tail` log; doosri query "cached" dikhayegi.
  * Authoritative alternative: BIND9 (`named`, zone file with SOA/NS/A) ya Unbound (recursive) — note ke liye.

**Hint 3 — Skeleton**
    
    
    # add to /tmp/dnsmasq-lab.conf:
    #   domain-needed
    #   bogus-priv
    #   server=1.1.1.1
    #   address=/web.lab.local/192.168.100.10
    #   log-queries
    #   cache-size=1000
    ip netns exec srv dnsmasq -d -C /tmp/dnsmasq-lab.conf
    # client
    ip netns exec client dig @192.168.100.1 web.lab.local +short    # 192.168.100.10
    ip netns exec client dig @192.168.100.1 example.com +short      # upstream (if reachable)
    # query twice -> 2nd is cached (see log)
    

Details → Appendix E.

* * *

## 6\. Scenario F — Chaos! Troubleshooting (tunnels + DNS/DHCP)

### 🎯 The Scenario

**Troubleshooting challenge.** Instructor ek (ya zyada) fault inject karega tunnel ya DNS/DHCP setup mein. Candidate ko diagnose karke fix karna hai aur **root cause** batana hai.

Possible faults (candidate ko nahi pata kaunsa):

  * **GRE:** galat `remote` IP; `ip_gre` module nahi; inner route gayab; MTU bahut chhoti.
  * **VXLAN:** **VNI mismatch** (ek site 10, doosra 20); FDB entry gayab; `dstport` mismatch; underlay par UDP 4789 DROP.
  * **WireGuard:** galat peer **public key** ; `allowed-ips` bahut narrow/galat; galat **endpoint port** ; firewall ne UDP 51820 block kiya.
  * **DHCP:** dnsmasq band/galat interface; `dhcp-range` missing; UDP 67/68 block; client galat segment par.
  * **DNS:** galat/missing `server=` upstream; client ka resolver galat (resolv.conf); local record typo; port 53 block.



> Setup: candidate ko known-good environment do, instructor `inject-fault.sh` (Appendix Z) chalata hai. Candidate fix + verify.

### 📋 Requirements (candidate)

  1. **Symptom** clearly describe karo.
  2. **Layer/encapsulation-aware** diagnose karo — tunnel ke do levels hote hain: **underlay** (transport) aur **overlay** (inner). Pehle underlay check karo (peer underlay ping?), phir overlay.
  3. **Root cause** \+ **minimal fix**.
  4. **Verify** : relevant ping/dig/dhcp + (tunnels mein) `tcpdump` se encapsulation confirm.



### ✅ Success Criteria

  * Tunnel: inner ping wapas chale; `tcpdump` par sahi encapsulation (proto gre / udp 4789 / udp 51820).
  * DHCP: client ko range ke andar IP mile.
  * DNS: `dig` sahi answer de.
  * Candidate ek-do line mein cause + fix bole.



### 💡 Hints (methodology)

**Hint 1 — Tunnel troubleshooting mindset (two layers!)**

  * Tunnel fail ho to **hamesha pehle underlay verify karo** : kya `siteA` underlay se `siteB` underlay ko ping kar paa raha (198.51.100.x)? Agar **underlay tuta** hai to overlay kabhi nahi chalega — overlay config dekhna time waste hai.
  * Underlay theek hai par inner fail → ab **tunnel config** : endpoints/keys/VNI/FDB/routes/MTU.
  * **MTU symptom** distinctive hai: **chhota ping chalta hai, bada transfer/`ping -s 1400 -M do` fail** → encapsulation MTU issue.
  * **`tcpdump` underlay interface par** sach bolta hai: encapsulated packets ja rahe? aa rahe? proto/port sahi? Ek-tarfa traffic = firewall ya return-route/allowed-ips issue.

**Hint 2 — Symptom → kahaan dekhna hai (decision table)**

Symptom| Pehle yeh check karo  
---|---  
GRE inner ping fail, underlay ok| `ip -d link show gre1` local/remote sahi? inner IP/route? `modprobe ip_gre`? MTU?  
VXLAN inner ping fail, underlay ok| dono ends ka **VNI same**? `bridge fdb show dev vxlan10` remote entry? `dstport` same? tcpdump udp 4789  
WG no handshake| `wg show` latest-handshake 0? peer **pubkey** sahi? endpoint **port** sahi? UDP 51820 reachable?  
WG handshake ok par ping fail| **allowed-ips** galat/narrow (inner IP cover nahi)? inner route?  
Tunnel up par bade packets atke| **MTU** : `ping -M do -s 1400 <inner>`; inner MTU ghatao  
DHCP koi IP nahi| dnsmasq chal raha? sahi `interface=`? `dhcp-range`? client same segment? UDP 67/68? `tcpdump port 67 or 68`  
DNS local naam fail| dnsmasq `address=` typo? client ka resolver `.1` hai?  
DNS public fail, local ok| `server=` upstream missing/galat? port 53 / network?  
  
Underlay-vs-overlay confusion = sabse common galti. Pehle underlay.

**Hint 3 — Diagnostic command toolbox**
    
    
    # Underlay first
    ip netns exec siteA ping -c2 198.51.100.2
    ip netns exec siteA tcpdump -ni A-ul    # kuch ja raha hai?
    
    # GRE
    ip -d link show gre1 ; ip route ; modprobe ip_gre ; ip link show gre1
    ip netns exec siteA tcpdump -ni A-ul proto gre
    
    # VXLAN
    ip -d link show vxlan10                 # id (VNI), dstport, local
    bridge fdb show dev vxlan10             # remote VTEP present?
    ip netns exec siteA tcpdump -ni A-ul udp port 4789
    
    # WireGuard
    wg show ; wg show wg0 allowed-ips ; wg show wg0 latest-handshakes
    ip netns exec siteA tcpdump -ni A-ul udp port 51820
    
    # DHCP / DNS
    ps aux | grep dnsmasq ; ss -ulnp        # listening on 53/67?
    ip netns exec srv tcpdump -ni s-lan port 67 or port 68
    ip netns exec client dig @192.168.100.1 web.lab.local
    cat /etc/resolv.conf                    # client resolver correct?
    

Fault-specific fixes → Appendix F (spoilers). Pehle khud dhoondo!

* * *

## 7\. Appendix: Solution Sketches (spoilers!)

> ⚠️ Pehle khud karo.

**Appendix A — GRE**
    
    
    modprobe ip_gre
    ip netns exec siteA ip link add gre1 type gre local 198.51.100.1 remote 198.51.100.2 ttl 255
    ip netns exec siteA ip addr add 10.99.0.1/30 dev gre1 ; ip netns exec siteA ip link set gre1 up
    ip netns exec siteB ip link add gre1 type gre local 198.51.100.2 remote 198.51.100.1 ttl 255
    ip netns exec siteB ip addr add 10.99.0.2/30 dev gre1 ; ip netns exec siteB ip link set gre1 up
    ip netns exec siteA ping -c3 10.99.0.2
    # route a subnet behind B (if B has 10.0.20.0/24):
    ip netns exec siteA ip route add 10.0.20.0/24 dev gre1
    # MTU fix if needed: ip link set gre1 mtu 1476
    

**Appendix B — VXLAN**
    
    
    modprobe vxlan
    ip netns exec siteA ip link add vxlan10 type vxlan id 10 dstport 4789 local 198.51.100.1 dev A-ul nolearning
    ip netns exec siteA bridge fdb append 00:00:00:00:00:00 dev vxlan10 dst 198.51.100.2
    ip netns exec siteA ip addr add 10.0.10.1/24 dev vxlan10 ; ip netns exec siteA ip link set vxlan10 up
    ip netns exec siteB ip link add vxlan10 type vxlan id 10 dstport 4789 local 198.51.100.2 dev B-ul nolearning
    ip netns exec siteB bridge fdb append 00:00:00:00:00:00 dev vxlan10 dst 198.51.100.1
    ip netns exec siteB ip addr add 10.0.10.2/24 dev vxlan10 ; ip netns exec siteB ip link set vxlan10 up
    ip netns exec siteA ping -c3 10.0.10.2
    # both ends VNI MUST match (10). MTU: ip link set vxlan10 mtu 1450
    

**Appendix C — WireGuard**
    
    
    wg genkey | tee A.priv | wg pubkey > A.pub
    wg genkey | tee B.priv | wg pubkey > B.pub
    # A
    ip netns exec siteA ip link add wg0 type wireguard
    ip netns exec siteA ip addr add 10.77.0.1/24 dev wg0
    ip netns exec siteA wg set wg0 private-key ./A.priv listen-port 51820 peer $(cat B.pub) endpoint 198.51.100.2:51820 allowed-ips 10.77.0.2/32
    ip netns exec siteA ip link set wg0 up
    # B
    ip netns exec siteB ip link add wg0 type wireguard
    ip netns exec siteB ip addr add 10.77.0.2/24 dev wg0
    ip netns exec siteB wg set wg0 private-key ./B.priv listen-port 51820 peer $(cat A.pub) endpoint 198.51.100.1:51820 allowed-ips 10.77.0.1/32
    ip netns exec siteB ip link set wg0 up
    ip netns exec siteA ping -c3 10.77.0.2 ; ip netns exec siteA wg show wg0
    # common fix: allowed-ips must include peer's inner IP; pubkey must be the PEER's (not own)
    

**Appendix D — DHCP (dnsmasq)**
    
    
    cat > /tmp/dnsmasq-lab.conf <<'EOF'
    interface=s-lan
    bind-interfaces
    dhcp-range=192.168.100.50,192.168.100.150,12h
    dhcp-option=3,192.168.100.1
    dhcp-option=6,192.168.100.1
    domain=lab.local
    log-dhcp
    EOF
    ip netns exec srv dnsmasq -d -C /tmp/dnsmasq-lab.conf
    ip netns exec client dhclient -v c-lan    # or: dhcpcd c-lan
    ip netns exec client ip addr show c-lan   # 192.168.100.x
    ip netns exec client ip route             # default via .1
    # leases: /var/lib/misc/dnsmasq.leases (or see -d log)
    

**Appendix E — DNS (dnsmasq)**
    
    
    # append to /tmp/dnsmasq-lab.conf:
    #   domain-needed
    #   bogus-priv
    #   server=1.1.1.1
    #   address=/web.lab.local/192.168.100.10
    #   log-queries
    #   cache-size=1000
    ip netns exec srv dnsmasq -d -C /tmp/dnsmasq-lab.conf
    ip netns exec client dig @192.168.100.1 web.lab.local +short   # 192.168.100.10
    ip netns exec client dig @192.168.100.1 example.com +short     # upstream
    # Authoritative alt: BIND9 named + zone file (SOA/NS/A), or Unbound for recursion.
    

**Appendix F — Chaos faults: symptom → cause → fix**

Fault| Symptom| Root cause| Fix  
---|---|---|---  
GRE remote wrong| inner ping fail, underlay ok| endpoint mismatch| recreate gre1 with correct `remote`  
`ip_gre` not loaded| gre1 add fails / no traffic| module missing| `modprobe ip_gre`  
GRE inner route gone| tunnel up, remote subnet unreachable| missing route| `ip route add <subnet> dev gre1`  
VXLAN VNI mismatch| inner ping fail, udp 4789 seen both ways| VNI differs (10 vs 20)| set same `id` both ends  
VXLAN FDB missing| no traffic to remote VTEP| no flood entry| `bridge fdb append 00:..00 dev vxlan10 dst <peer>`  
UDP 4789 blocked| encap leaves but none arrives| firewall drop| allow udp 4789 on underlay path  
WG wrong pubkey| `wg show` handshake stays 0| peer key incorrect| set correct PEER public key  
WG allowed-ips too narrow| handshake ok, ping fail| inner IP not in allowed-ips| widen allowed-ips to cover peer inner IP  
WG wrong endpoint port| no handshake| port mismatch| fix `endpoint <ip>:51820`  
dnsmasq down / wrong iface| no DHCP / no DNS| service/interface| start dnsmasq with `interface=s-lan`  
dhcp-range missing| client gets no lease| no pool| add `dhcp-range=...`  
UDP 67/68 blocked| DISCOVER sent, no OFFER| firewall| allow 67/68  
DNS upstream missing| local ok, public fail| no `server=`| add upstream `server=1.1.1.1`  
client resolver wrong| dig @server works, plain lookup fails| resolv.conf| point resolver to .1 (or re-DHCP)  
  
**Tell-tales:** _underlay ping fail_ → fix underlay first; _encap leaves but none arrives_ → firewall/port; _handshake 0_ → key/endpoint/port; _handshake ok ping fail_ → allowed-ips/route; _small ok big fail_ → MTU; _DISCOVER but no OFFER_ → DHCP server/segment/firewall.

* * *

## 8\. Appendix Z: Instructor Fault-Injection & Reset Scripts

> Instructor ke liye. Candidate ko mat dikhao jab tak solve na ho. 🙂

### Z.1 — Reset (rebuild clean)
    
    
    #!/usr/bin/env bash
    # reset-lab.sh
    sudo pkill -f 'dnsmasq.*dnsmasq-lab.conf' 2>/dev/null || true
    for ns in siteA siteB srv client; do sudo ip netns del $ns 2>/dev/null || true; done
    sudo ip link del br-underlay 2>/dev/null || true
    sudo ip link del br-lan 2>/dev/null || true
    sleep 1
    bash underlay-setup.sh
    bash lan-setup.sh
    echo "Clean lab ready. Rebuild your tunnels / dnsmasq as needed."
    

### Z.2 — Random fault injector (assumes tunnels + dnsmasq already up)
    
    
    #!/usr/bin/env bash
    # inject-fault.sh — picks ONE random fault. Don't reveal to candidate.
    F=$(( (RANDOM % 12) + 1 ))
    case $F in
     1) sudo ip netns exec siteA ip link del gre1 2>/dev/null; sudo ip netns exec siteA ip link add gre1 type gre local 198.51.100.1 remote 198.51.100.99 ttl 255; sudo ip netns exec siteA ip addr add 10.99.0.1/30 dev gre1; sudo ip netns exec siteA ip link set gre1 up ;;  # GRE wrong remote
     2) sudo ip netns exec siteA ip route del 10.0.20.0/24 2>/dev/null || true ;;                              # GRE inner route gone
     3) sudo ip netns exec siteB ip link set vxlan10 type vxlan id 20 2>/dev/null || true ;;                   # VXLAN VNI mismatch (recreate may be needed)
     4) sudo ip netns exec siteA bridge fdb del 00:00:00:00:00:00 dev vxlan10 2>/dev/null || true ;;           # VXLAN FDB gone
     5) sudo ip netns exec siteA iptables -A INPUT -p udp --dport 4789 -j DROP ;;                              # block VXLAN
     6) sudo ip netns exec siteA wg set wg0 peer $(cat B.pub) allowed-ips 10.88.0.0/32 2>/dev/null || true ;;  # WG allowed-ips wrong
     7) sudo ip netns exec siteA wg set wg0 peer $(cat B.pub) endpoint 198.51.100.2:51999 2>/dev/null || true ;; # WG wrong port
     8) sudo ip netns exec siteA iptables -A INPUT -p udp --dport 51820 -j DROP ;;                             # block WG
     9) sudo pkill -f 'dnsmasq.*dnsmasq-lab.conf' ;;                                                           # DHCP/DNS down
     10) sudo sed -i 's/^server=1.1.1.1/#server=1.1.1.1/' /tmp/dnsmasq-lab.conf; sudo pkill -HUP -f dnsmasq ;; # DNS upstream removed
     11) sudo ip netns exec siteA ip link set gre1 mtu 600 2>/dev/null || true ;;                              # GRE tiny MTU
     12) sudo ip netns exec srv iptables -A INPUT -p udp --dport 67 -j DROP ;;                                 # block DHCP
    esac
    echo "Fault injected. Candidate: diagnose & fix. (instructor note: #$F)"
    

### Z.3 — Quick verify
    
    
    sudo ip netns exec siteA ping -c2 10.99.0.2      # GRE
    sudo ip netns exec siteA ping -c2 10.0.10.2      # VXLAN
    sudo ip netns exec siteA ping -c2 10.77.0.2      # WireGuard
    sudo ip netns exec client dig @192.168.100.1 web.lab.local +short
    

* * *

## 9\. Reference Links

> Offline-likha hai — links verify kar lein.

  * GRE / IP tunneling (`ip-link`/`ip-tunnel`) — https://man7.org/linux/man-pages/man8/ip-tunnel.8.html
  * Kernel: GRE — https://www.kernel.org/doc/html/latest/networking/gre.html
  * VXLAN (kernel docs) — https://www.kernel.org/doc/Documentation/networking/vxlan.txt
  * VXLAN how-to (Vincent Bernat) — https://vincent.bernat.ch/en/blog/2017-vxlan-linux
  * WireGuard official — https://www.wireguard.com/
  * WireGuard quickstart — https://www.wireguard.com/quickstart/
  * `wg`/`wg-quick` man pages — https://git.zx2c4.com/wireguard-tools/about/
  * dnsmasq man page — https://thekelleys.org.uk/dnsmasq/docs/dnsmasq-man.html
  * dnsmasq setup (Arch) — https://wiki.archlinux.org/title/Dnsmasq
  * ISC Kea DHCP (modern) — https://www.isc.org/kea/
  * BIND9 (authoritative/recursive DNS) — https://bind9.readthedocs.io/
  * Unbound (recursive resolver) — https://nlnetlabs.nl/documentation/unbound/
  * `dig` man page — https://man7.org/linux/man-pages/man1/dig.1.html



* * *

_Tunnels mein hamesha do duniya hoti hain —**underlay** aur **overlay**. Troubleshoot karte waqt pehle underlay, phir overlay. DNS/DHCP mein "kaun serve kar raha, client kis segment par, kaunse ports khule" — yeh teen sawaal 90% problems solve kar dete hain. MTU ko mat bhoolna! Keyboard par karo. 🧠🛠️_
