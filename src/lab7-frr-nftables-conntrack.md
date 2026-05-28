# Lab 7 — Routing Protocols (FRR: OSPF/BGP) + nftables/iptables + conntrack Deep-Dive — Scenario & Hints Edition (Hinglish)

> Series ka Lab 7: dynamic routing **FRR (OSPF, BGP)** aur Linux packet filtering **nftables / iptables + connection tracking (conntrack)** — deep dive ke saath. Plus chaos troubleshooting.
> 
> Format: 🎯 scenario → 📋 requirements → ✅ success criteria → 💡 progressive hints (collapsible). End mein **Appendix: Solution Sketches** \+ instructor fault scripts.

* * *

## Table of Contents

  0. Setup, Concepts & Tools
  1. Scenario A — OSPF (multi-router, single area)
  2. Scenario B — OSPF areas + redistribution
  3. Scenario C — BGP (eBGP between two AS)
  4. Scenario D — nftables stateful firewall
  5. Scenario E — iptables equivalents + NAT
  6. Scenario F — conntrack deep-dive
  7. Scenario G — Chaos! Routing + firewall troubleshooting
  8. Appendix: Solution Sketches (spoilers!)
  9. Appendix Z: Instructor Fault Scripts
  10. Reference Links



* * *

## 0\. Setup, Concepts & Tools

### Concepts (jaldi se)

  * **OSPF** = link-state IGP (ek autonomous system ke andar). Routers hello se neighbors banate hain, LSAs flood karte hain, Dijkstra (SPF) se shortest path nikalte hain. Areas se scale.
  * **BGP** = path-vector EGP (autonomous systems ke beech). Neighbors manually configure hote hain (AS numbers), prefixes advertise hote hain with path attributes.
  * **FRR (FRRouting)** = ek suite (`ospfd`, `bgpd`, `zebra` = RIB manager) jise aap **vtysh** (Cisco-like CLI) se config karte ho.
  * **nftables** = modern Linux firewall (tables/chains/hooks/sets/maps), `nft` se. **iptables** legacy (ab `iptables-nft` backend par). **conntrack** = kernel ka connection tracker jo stateful firewalling + NAT enable karta hai.



### ⚠️ Environment note

FRR ek host par **ek instance** chalata hai. Multi-router lab ke liye:

  * **Recommended:** chhote **containers/VMs** per router (har router apna FRR).
  * **Namespaces:** possible hai par har router ke liye alag FRR instance + config-dir chahiye (advanced). Lab clarity ke liye containers/VMs use karo; configs (vtysh) wahi rahenge.
  * nftables/conntrack scenarios single host (ya ek router namespace) par aaram se chalte hain.



### Topology (routing)
    
    
       [R1] AS65001            [R2]                 [R3] AS65003
       lo:1.1.1.1   --10.0.12.0/30--   2.2.2.2   --10.0.23.0/30--   3.3.3.3
       LAN 192.168.1.0/24                                 LAN 192.168.3.0/24
       (OSPF area 0 across R1-R2-R3; BGP eBGP R1<->R3 via R2 transit or directly)
    

### Install
    
    
    # Ubuntu
    sudo apt install -y frr frr-pythontools nftables iptables conntrack tcpdump iproute2
    # Rocky
    sudo dnf install -y frr nftables iptables-nft conntrack-tools tcpdump iproute
    # enable FRR daemons: edit /etc/frr/daemons -> ospfd=yes, bgpd=yes ; then:
    sudo systemctl enable --now frr
    

* * *

## 1\. Scenario A — OSPF (multi-router, single area)

### 🎯 The Scenario

Teen routers (R1–R2–R3) ke beech **OSPF area 0** chalao taaki har router doosre ki LANs/loopbacks **dynamically** seekh le (static routes ke bina). R1 ki LAN se R3 ki LAN tak reachability prove karo.

### 📋 Requirements

  1. Har router par interfaces + loopback; OSPF enable on the links + LANs (area 0).
  2. OSPF neighbors **FULL** state mein.
  3. R1 ko R3 ki LAN ka route OSPF se mile; end-to-end ping.



### ✅ Success Criteria

  * `show ip ospf neighbor` → FULL.
  * `show ip route ospf` → remote LANs as O routes.
  * R1 LAN host → R3 LAN host ping ✅.



### 💡 Hints

**Hint 1 — Soch**

  * OSPF neighbors hello packets se banate hain (same subnet, matching **area** , **hello/dead timers** , **MTU** , auth). Mismatch = stuck in Init/ExStart.
  * `network <prefix> area 0` (ya per-interface `ip ospf area`) se OSPF us interface par chalega.
  * Loopbacks ko advertise karo taaki stable router-id/reachability mile.

**Hint 2 — Toolbox**

  * vtysh: `vtysh -c 'conf t' -c 'router ospf' -c 'network 10.0.12.0/30 area 0' ...` ya `vtysh` interactive.
  * `router ospf` → `network <p> area 0` (har connected subnet jise advertise karna ho).
  * Verify: `show ip ospf neighbor`, `show ip route ospf`, `show ip ospf interface`.
  * Debug: `show ip ospf neighbor` state; MTU check (`ip link`); `debug ospf ...`.

**Hint 3 — Skeleton**
    
    
    # R2 (transit) vtysh
    conf t
     router ospf
      network 10.0.12.0/30 area 0
      network 10.0.23.0/30 area 0
     exit
    # R1
     router ospf
      network 10.0.12.0/30 area 0
      network 192.168.1.0/24 area 0
    # R3
     router ospf
      network 10.0.23.0/30 area 0
      network 192.168.3.0/24 area 0
    # verify
    show ip ospf neighbor        # FULL
    show ip route ospf           # O routes to remote LANs
    

Details → Appendix A.

* * *

## 2\. Scenario B — OSPF areas + redistribution

### 🎯 The Scenario

Scale ke liye **multiple areas** : R1–R2 area 0 (backbone), R2–R3 area 1. R2 **ABR** (Area Border Router) banega. Bonus: ek static route (ya connected) ko OSPF mein **redistribute** karo aur dusre routers par dekho.

### 📋 Requirements

  1. R2–R3 link area 1; R2 = ABR.
  2. Inter-area routes (`O IA`) dikhें.
  3. Redistribute static/connected; doosre router par `O E2` external route.



### ✅ Success Criteria

  * `show ip route ospf` par `O IA` (inter-area) aur `O E2` (external) routes.
  * End-to-end reachability bani rahe.



### 💡 Hints

**Hint 1 — Soch**

  * Areas LSA flooding ko contain karte hain. **ABR** do areas mein hota hai aur inter-area routes summarize/advertise karta hai.
  * **Redistribution** = doosre source (static/connected/BGP) ke routes ko OSPF mein laana — yeh **external (E1/E2)** ban jaate hain.

**Hint 2 — Toolbox**

  * R2: `router ospf` → `network <R2-R3 link> area 1` (R1 link area 0).
  * Redistribute: `redistribute connected` / `redistribute static` (under `router ospf`).
  * Verify: `show ip ospf border-routers`, `show ip route ospf` (IA/E2 codes).

**Hint 3 — Skeleton**
    
    
    # R2
    router ospf
     network 10.0.12.0/30 area 0
     network 10.0.23.0/30 area 1
     redistribute connected
    # R3 link in area 1
    # verify: show ip route ospf  -> O IA / O E2
    

Details → Appendix B.

* * *

## 3\. Scenario C — BGP (eBGP between two AS)

### 🎯 The Scenario

Do autonomous systems — **AS65001 (R1)** aur **AS65003 (R3)** — ke beech **eBGP** peering banao (R2 transit ya direct link). Har AS apni LAN prefix advertise kare; doosra use BGP se seekhe.

### 📋 Requirements

  1. eBGP neighbor relationship (remote-as), peer IPs.
  2. Har side apni prefix `network` statement se advertise.
  3. BGP session **Established** ; prefixes exchange.



### ✅ Success Criteria

  * `show ip bgp summary` → neighbor state **Established** , prefixes received > 0.
  * `show ip bgp` → learned prefixes with AS-path.
  * End-to-end ping via BGP-learned routes.



### 💡 Hints

**Hint 1 — Soch**

  * BGP neighbors **manually** define hote hain: peer IP + remote AS. eBGP = alag AS numbers (TTL 1 by default — direct-connected; multi-hop ke liye `ebgp-multihop`).
  * Prefix advertise: `network <prefix>` (jo RIB mein hona chahiye) ya `redistribute`.
  * Session na bane to: peer reachable? AS numbers sahi? TCP 179 khula? `ebgp-multihop` chahiye (non-directly-connected)?

**Hint 2 — Toolbox**

  * `router bgp 65001` → `neighbor <peer-ip> remote-as 65003` → `network 192.168.1.0/24`.
  * Multi-hop: `neighbor <ip> ebgp-multihop 2` \+ a route to peer.
  * Verify: `show ip bgp summary`, `show ip bgp`, `show bgp neighbors <ip>`.
  * Debug: `show ip bgp neighbors <ip>` (state), TCP 179 reachability.

**Hint 3 — Skeleton**
    
    
    # R1 (AS65001)
    router bgp 65001
     neighbor 10.0.13.3 remote-as 65003
     network 192.168.1.0/24
    # R3 (AS65003)
    router bgp 65003
     neighbor 10.0.13.1 remote-as 65001
     network 192.168.3.0/24
    # verify
    show ip bgp summary       # Established
    show ip bgp               # prefixes + AS-path
    

Details → Appendix C.

* * *

## 4\. Scenario D — nftables stateful firewall

### 🎯 The Scenario

Ek router/host par **nftables** se ek **stateful firewall** banao: default-drop input, established/related allow, SSH + ICMP allow, ek service port allow via a **named set** , aur forward chain mein selective allow. Logging bhi.

### 📋 Requirements

  1. `inet filter` table; input/forward/output chains with hooks + priorities.
  2. **ct state established,related accept** \+ **invalid drop**.
  3. Allow loopback, ICMP, SSH(22); allowed TCP ports ek **set** se.
  4. Default policy **drop** (input/forward); ek log rule.



### ✅ Success Criteria

  * `nft list ruleset` mein structured rules.
  * Allowed ports reachable, baaki refused/dropped.
  * `nft ... counter`/log se hits dikhein.



### 💡 Hints

**Hint 1 — Soch**

  * nftables mein aap **table** → **chains** (jo netfilter **hooks** se attach hote: input/forward/output, priority) → **rules** banate ho. `inet` family IPv4+IPv6 dono.
  * **Stateful** : pehla rule `ct state established,related accept`, `ct state invalid drop` — phir naye connections ko selectively allow.
  * **Sets/maps** se rules compact: allowed ports ek set mein.

**Hint 2 — Toolbox**

  * Table/chain: `nft add table inet filter`; `nft 'add chain inet filter input { type filter hook input priority 0; policy drop; }'`.
  * Stateful: `nft add rule inet filter input ct state established,related accept`; `... ct state invalid drop`.
  * Loopback/icmp/ssh: `iif lo accept`, `ip protocol icmp accept`, `tcp dport 22 accept`.
  * Set: `nft 'add set inet filter okports { type inet_service; elements = {80,443} }'`; `nft add rule inet filter input tcp dport @okports accept`.
  * Log + counter: `... log prefix "DROP " counter`.
  * Inspect: `nft list ruleset`, `nft list set inet filter okports`.

**Hint 3 — Skeleton**
    
    
    nft add table inet filter
    nft 'add chain inet filter input  { type filter hook input  priority 0; policy drop; }'
    nft 'add chain inet filter forward{ type filter hook forward priority 0; policy drop; }'
    nft 'add chain inet filter output { type filter hook output priority 0; policy accept; }'
    nft add rule inet filter input iif lo accept
    nft add rule inet filter input ct state established,related accept
    nft add rule inet filter input ct state invalid drop
    nft add rule inet filter input ip protocol icmp accept
    nft add rule inet filter input tcp dport 22 accept
    nft 'add set inet filter okports { type inet_service; elements = {80,443} }'
    nft add rule inet filter input tcp dport @okports accept
    nft add rule inet filter input counter log prefix "INPUT-DROP "
    

Details → Appendix D.

* * *

## 5\. Scenario E — iptables equivalents + NAT

### 🎯 The Scenario

Same firewall ko **iptables** syntax mein samjho (legacy/`iptables-nft`), aur ek **NAT** add karo (MASQUERADE for outbound, DNAT for a service) — taaki dono toolchains ka rishta clear ho.

### 📋 Requirements

  1. iptables: default DROP INPUT, established/related allow, SSH/ICMP allow.
  2. NAT: POSTROUTING MASQUERADE (LAN→uplink), PREROUTING DNAT (port forward).
  3. `iptables -S` / `iptables -t nat -L` se verify; note ki yeh `nft` backend par chal raha.



### ✅ Success Criteria

  * iptables ruleset stateful + working.
  * Outbound NAT + a port-forward functional (conntrack se return path).
  * `iptables-save` aur `nft list ruleset` dono mein dikhe (same backend).



### 💡 Hints

**Hint 1 — Soch**

  * iptables chains: INPUT/FORWARD/OUTPUT (filter), PREROUTING/POSTROUTING (nat). Modern distros par `iptables` actually `nft` backend use karta hai (`iptables-nft`).
  * Stateful: `-m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT`.
  * NAT: POSTROUTING MASQUERADE (SNAT), PREROUTING DNAT (Lab 2 jaisa).

**Hint 2 — Toolbox**

  * `iptables -P INPUT DROP`; `iptables -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT`; `-A INPUT -i lo -j ACCEPT`; `-A INPUT -p tcp --dport 22 -j ACCEPT`; `-A INPUT -p icmp -j ACCEPT`.
  * NAT: `iptables -t nat -A POSTROUTING -s <lan> -o <uplink> -j MASQUERADE`; `iptables -t nat -A PREROUTING -i <uplink> -p tcp --dport 8080 -j DNAT --to-destination <ip>:80`.
  * Show: `iptables -S`, `iptables -t nat -S`, `iptables-save`; compare `nft list ruleset`.

**Hint 3 — Skeleton**
    
    
    iptables -P INPUT DROP
    iptables -A INPUT -i lo -j ACCEPT
    iptables -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
    iptables -A INPUT -m conntrack --ctstate INVALID -j DROP
    iptables -A INPUT -p tcp --dport 22 -j ACCEPT
    iptables -A INPUT -p icmp -j ACCEPT
    # NAT
    iptables -t nat -A POSTROUTING -s 192.168.1.0/24 -o eth1 -j MASQUERADE
    iptables -t nat -A PREROUTING -i eth1 -p tcp --dport 8080 -j DNAT --to-destination 192.168.1.20:80
    

Details → Appendix E.

* * *

## 6\. Scenario F — conntrack deep-dive

### 🎯 The Scenario

Connection tracking ko andar se samjho: live connections dekho, states observe karo (NEW/ESTABLISHED/RELATED/INVALID), NAT translations, table limits aur tuning, aur ek **conntrack table full** situation simulate karke effect dekho.

### 📋 Requirements

  1. Live conntrack table + events monitor.
  2. NAT entry dikhao (Scenario E ke saath): original + reply tuple.
  3. Table stats, max, timeouts inspect; ek limit choti karke "table full" ka effect dekho (controlled).
  4. Helper (e.g. FTP) ka RELATED concept samjho.



### ✅ Success Criteria

  * `conntrack -L` mein active flows (states + NAT tuples).
  * `conntrack -E` se live events.
  * `conntrack -S` / sysctl se max/count; limit ghatane par naye connections drop (logs).



### 💡 Hints

**Hint 1 — Soch**

  * Har connection ka kernel ek entry rakhta hai (original tuple + reply tuple). Yahi **stateful firewall** (established/related) aur **NAT** (reply ko wapas translate karna) enable karta hai.
  * **RELATED** = ek helper ne identify kiya ki yeh naya connection ek existing ka part hai (FTP data, ICMP errors).
  * Table ka size limited hai (`nf_conntrack_max`). Full hone par naye connections drop + "table full dropping packet" logs — DDoS/high-traffic ka classic symptom.

**Hint 2 — Toolbox**

  * List/events/stats: `conntrack -L`, `conntrack -E`, `conntrack -S`.
  * Counts/limits: `sysctl net.netfilter.nf_conntrack_count` / `nf_conntrack_max`; `cat /proc/sys/net/netfilter/nf_conntrack_max`.
  * Timeouts: `sysctl net.netfilter.nf_conntrack_tcp_timeout_established`.
  * Helpers: `nft 'add rule ... ct helper set "ftp"'` (modern needs explicit helper assignment), module `nf_conntrack_ftp`.
  * "Full" sim: `sysctl -w net.netfilter.nf_conntrack_max=64` then open many connections; watch `dmesg`/drops. (reset after!)

**Hint 3 — Skeleton**
    
    
    conntrack -L                       # active flows + states
    conntrack -E &                     # live events (open/close)
    # generate traffic (ping, curl, iperf) and watch entries appear
    conntrack -S                       # per-cpu stats (insert/drop)
    sysctl net.netfilter.nf_conntrack_max net.netfilter.nf_conntrack_count
    # table-full demo (controlled):
    sysctl -w net.netfilter.nf_conntrack_max=64
    #   open >64 connections -> drops + dmesg "nf_conntrack: table full"
    sysctl -w net.netfilter.nf_conntrack_max=262144   # restore sane value
    

Details → Appendix F.

* * *

## 7\. Scenario G — Chaos! Routing + firewall troubleshooting

### 🎯 The Scenario

Instructor fault inject karta hai; candidate diagnose + fix. Faults:

  * **OSPF:** area mismatch; hello/dead timer mismatch; **MTU mismatch** (stuck ExStart/Exchange); passive-interface on a transit link; wrong network statement.
  * **BGP:** wrong remote-as; peer unreachable / TCP 179 blocked; missing `network`/route; need `ebgp-multihop`.
  * **Firewall:** forward chain dropping transit; established-rule missing (return traffic dropped); NAT missing (LAN can't reach out).
  * **conntrack:** table full (max too low); asymmetric routing → INVALID drops.



### 💡 Hints

**Hint 1 — Methodology**

  * **Routing:** "neighbor nahi banta" → L1/L3 reachable? area/timers/MTU/auth? `show ip ospf neighbor` state batata hai exactly kahaan atka (Init/ExStart/Exchange). BGP "Idle/Active/Connect" = TCP/AS issue; "OpenSent/Confirm" = AS/auth.
  * **Firewall:** ping/connection fail par — kya **forward chain** drop kar raha? kya **established/related** allow hai (return traffic)? `nft list ruleset` \+ counters dekho kaunsi rule hit ho rahi.
  * **conntrack:** intermittent drops/"INVALID" → asymmetric path (reply dusre raaste); table full → `conntrack -S` drops + dmesg.

**Hint 2 — Decision table**

Symptom| Check  
---|---  
OSPF stuck ExStart/Exchange| **MTU mismatch** (`ip link` both ends), or auth  
OSPF no neighbor at all| area mismatch, hello/dead, subnet/mask, passive-interface  
BGP Idle/Active| peer IP reachable? TCP 179? AS number?  
BGP Established but no prefixes| missing `network`/redistribute; route in RIB?  
transit ping fails| FORWARD chain drop; `ip_forward`?  
return traffic dropped| missing `ct state established,related accept`  
LAN can't reach internet| NAT/MASQUERADE missing  
intermittent INVALID drops| asymmetric routing; conntrack sees one direction  
new conns drop under load| `nf_conntrack_max` too low (table full)  
  
**Hint 3 — Diagnostic toolbox**
    
    
    # Routing (vtysh / show commands)
    show ip ospf neighbor ; show ip ospf interface ; show ip route ospf
    show ip bgp summary ; show ip bgp ; show bgp neighbors <ip>
    ip route ; ping ; traceroute ; ip link  (MTU!)
    # Firewall
    nft list ruleset ; nft list chain inet filter forward
    iptables -S ; iptables -t nat -S
    # conntrack
    conntrack -L ; conntrack -S ; conntrack -E
    sysctl net.netfilter.nf_conntrack_{count,max} ; dmesg | grep conntrack
    # truth
    tcpdump -ni <if> ...
    

Fixes → Appendix G.

* * *

## 8\. Appendix: Solution Sketches (spoilers!)

**Appendix A — OSPF single area**
    
    
    # /etc/frr/daemons: ospfd=yes ; systemctl restart frr
    # R1
    vtysh -c 'conf t' -c 'router ospf' -c 'network 10.0.12.0/30 area 0' -c 'network 192.168.1.0/24 area 0'
    # R2
    vtysh -c 'conf t' -c 'router ospf' -c 'network 10.0.12.0/30 area 0' -c 'network 10.0.23.0/30 area 0'
    # R3
    vtysh -c 'conf t' -c 'router ospf' -c 'network 10.0.23.0/30 area 0' -c 'network 192.168.3.0/24 area 0'
    # verify
    vtysh -c 'show ip ospf neighbor'   # FULL
    vtysh -c 'show ip route ospf'      # O routes
    

**Appendix B — OSPF areas + redistribution**
    
    
    # R2 (ABR)
    router ospf
     network 10.0.12.0/30 area 0
     network 10.0.23.0/30 area 1
     redistribute connected
    # verify: show ip ospf border-routers ; show ip route ospf  (O IA / O E2)
    

**Appendix C — eBGP**
    
    
    # /etc/frr/daemons: bgpd=yes ; systemctl restart frr
    # R1
    router bgp 65001
     neighbor 10.0.13.3 remote-as 65003
     network 192.168.1.0/24
    # R3
    router bgp 65003
     neighbor 10.0.13.1 remote-as 65001
     network 192.168.3.0/24
    # verify
    show ip bgp summary    # Established
    show ip bgp
    # non-adjacent peers: neighbor <ip> ebgp-multihop 2  (+ route to peer)
    

**Appendix D — nftables firewall**
    
    
    # (see Scenario D skeleton — full ruleset)
    nft add table inet filter
    nft 'add chain inet filter input  { type filter hook input  priority 0; policy drop; }'
    nft 'add chain inet filter forward{ type filter hook forward priority 0; policy drop; }'
    nft 'add chain inet filter output { type filter hook output priority 0; policy accept; }'
    nft add rule inet filter input iif lo accept
    nft add rule inet filter input ct state established,related accept
    nft add rule inet filter input ct state invalid drop
    nft add rule inet filter input ip protocol icmp accept
    nft add rule inet filter input tcp dport 22 accept
    nft 'add set inet filter okports { type inet_service; elements = {80,443} }'
    nft add rule inet filter input tcp dport @okports accept
    nft add rule inet filter input counter log prefix "INPUT-DROP "
    # forward allow established + selective:
    nft add rule inet filter forward ct state established,related accept
    nft add rule inet filter forward ip saddr 192.168.1.0/24 accept
    nft list ruleset
    

**Appendix E — iptables + NAT**
    
    
    iptables -P INPUT DROP
    iptables -A INPUT -i lo -j ACCEPT
    iptables -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
    iptables -A INPUT -m conntrack --ctstate INVALID -j DROP
    iptables -A INPUT -p tcp --dport 22 -j ACCEPT
    iptables -A INPUT -p icmp -j ACCEPT
    sysctl -w net.ipv4.ip_forward=1
    iptables -t nat -A POSTROUTING -s 192.168.1.0/24 -o eth1 -j MASQUERADE
    iptables -t nat -A PREROUTING -i eth1 -p tcp --dport 8080 -j DNAT --to-destination 192.168.1.20:80
    iptables -S ; iptables -t nat -S ; nft list ruleset    # same nft backend
    

**Appendix F — conntrack**
    
    
    conntrack -L ; conntrack -S ; conntrack -E &
    sysctl net.netfilter.nf_conntrack_max net.netfilter.nf_conntrack_count
    # FTP helper (RELATED): modprobe nf_conntrack_ftp ; assign via nft ct helper
    # table-full demo:
    sysctl -w net.netfilter.nf_conntrack_max=64   # open many conns -> dmesg "table full"
    sysctl -w net.netfilter.nf_conntrack_max=262144
    

**Appendix G — Chaos fixes**

Fault| Symptom| Fix  
---|---|---  
OSPF area mismatch| no neighbor| same area both ends  
OSPF MTU mismatch| stuck ExStart/Exchange| match MTU (or `ip ospf mtu-ignore`)  
passive-interface on transit| neighbor never forms| remove passive on that link  
BGP wrong remote-as| Idle/never Established| correct `remote-as`  
BGP peer unreachable / 179 blocked| Active/Connect| route to peer; allow TCP 179  
BGP no prefixes| Established, empty| add `network`/redistribute; prefix in RIB  
FORWARD drop| transit fails| allow forward (or add rule)  
missing established rule| return traffic dropped| add `ct state established,related accept`  
NAT missing| LAN no internet| add MASQUERADE  
conntrack max too low| drops under load| raise `nf_conntrack_max`  
asymmetric routing| INVALID drops| fix routes (symmetric) or relax INVALID handling  
  
* * *

## 9\. Appendix Z: Instructor Fault Scripts
    
    
    #!/usr/bin/env bash
    # inject-fault.sh (routing+fw) — picks one. Don't reveal. Adjust to your env.
    F=$(( (RANDOM % 8) + 1 ))
    case $F in
     1) vtysh -c 'conf t' -c 'interface eth0' -c 'ip ospf mtu 9000' ;;            # OSPF MTU mismatch
     2) vtysh -c 'conf t' -c 'router ospf' -c 'passive-interface eth0' ;;          # passive on transit
     3) vtysh -c 'conf t' -c 'router bgp 65001' -c 'no neighbor 10.0.13.3 remote-as 65003' -c 'neighbor 10.0.13.3 remote-as 65999' ;; # wrong AS
     4) nft add rule inet filter forward drop ;;                                   # forward drop
     5) nft delete rule inet filter input handle $(nft -a list chain inet filter input | awk '/established/{print $NF; exit}') 2>/dev/null ;; # remove established rule
     6) iptables -t nat -F POSTROUTING ;;                                          # NAT gone
     7) sysctl -w net.netfilter.nf_conntrack_max=64 ;;                             # conntrack table tiny
     8) iptables -A INPUT -p tcp --dport 179 -j DROP ;;                            # block BGP
    esac
    echo "Fault injected (#$F). Candidate: diagnose & fix."
    

* * *

## 10\. Reference Links

  * FRRouting docs — https://docs.frrouting.org/
  * FRR OSPF — https://docs.frrouting.org/en/latest/ospfd.html
  * FRR BGP — https://docs.frrouting.org/en/latest/bgp.html
  * nftables wiki — https://wiki.nftables.org/wiki-nftables/index.php/Main_Page
  * nftables quick reference — https://wiki.nftables.org/wiki-nftables/index.php/Quick_reference-nftables_in_10_minutes
  * iptables → nftables migration — https://wiki.nftables.org/wiki-nftables/index.php/Moving_from_iptables_to_nftables
  * conntrack-tools — https://conntrack-tools.netfilter.org/
  * Netfilter conntrack — https://www.netfilter.org/projects/conntrack-tools/
  * OSPF (RFC 2328) — https://datatracker.ietf.org/doc/html/rfc2328
  * BGP-4 (RFC 4271) — https://datatracker.ietf.org/doc/html/rfc4271



* * *

_OSPF neighbor state batata hai kahaan atka (MTU = ExStart ka classic culprit). BGP state = TCP/AS clue. Firewall mein established/related + forward chain 90% issues. conntrack stateful + NAT ka dil hai — table full = silent killer. show commands + counters + tcpdump. 🧠🛠️_
