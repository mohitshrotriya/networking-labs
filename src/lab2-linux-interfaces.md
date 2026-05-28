# Linux Interfaces Lab — Scenario & Hints Edition (Hinglish)

> Series ka agla lab: **Linux network interfaces aur unke types**. Hum **veth, bridges (STP on/off), bonds (multiple modes), VLANs (802.1Q + VLAN-aware bridge), tap/tun** , aur bonus mein **macvlan/ipvlan** explore karenge — sab **stock kernel** par.
> 
> Format wahi: har scenario → **🎯 problem** , **📋 requirements** , **✅ success criteria** , phir **💡 progressive hints** (collapsible). End mein **Appendix: Solution Sketches**. Pehle khud try karo, atko to hint kholo.

* * *

## Table of Contents

  0. Setup, Conventions & Interface Primer
  1. Scenario A — veth pairs (virtual cables)
  2. Scenario B — Linux Bridge (software switch)
  3. Scenario C — Bridge + STP (loop prevention, on/off)
  4. Scenario D — VLANs (802.1Q + VLAN-aware bridge)
  5. Scenario E — Bonding: active-backup (failover)
  6. Scenario F — Bonding: balance-rr & 802.3ad/LACP
  7. Scenario G — TAP & TUN devices
  8. Scenario H (Bonus) — macvlan & ipvlan
  9. Capstone — Bonded uplink + VLAN-aware bridge
  10. Appendix: Solution Sketches (spoilers!)
  11. Reference Links



* * *

## 0\. Setup, Conventions & Interface Primer

### Environment

  * **Best for single laptop:** Most of these labs **network namespaces + veth** par chal jaati hain (koi extra VM nahi). Bonds/VLAN-aware bridge ke liye namespaces still kaafi hain.
  * **VMs:** Agar real NICs/LACP feel chahiye to KVM/VirtualBox par 1 VM with multiple virtual NICs.
  * Kernel modules kabhi-kabhi load karne padte hain: `bonding`, `8021q`, `tun`, `br_netfilter`. (`modprobe <name>`)



### Tools you'll lean on

Tool| Kaam  
---|---  
`ip link` / `ip addr` (iproute2)| interfaces banana, type set, up/down  
`bridge`| bridge ports, STP, VLAN filtering (vlan-aware)  
`ip netns` \+ `veth`| virtual hosts + virtual cables  
`/proc/net/bonding/<bond>`| bond ka live status  
`nmcli` (Rocky) / Netplan (Ubuntu)| persistence  
`tcpdump`, `ping`, `ss`| verify/observe  
  
### Quick interface-type primer (padh lo, scenario isi par bante hain)

Interface| Yeh kya hai (1-line)| Typical use  
---|---|---  
**veth**|  Virtual ethernet **pair** — ek sira andar, ek bahar; ek "cable" jaisa| namespaces/containers ko jodna  
**bridge**|  Software **Layer-2 switch**|  VMs/containers/ports ko ek L2 segment mein jodna  
**STP**|  Spanning Tree Protocol — bridge loops todta hai| redundant links par loop/broadcast storm rokna  
**bond**|  Multiple NICs ko ek logical interface| redundancy (failover) ya throughput aggregation  
**VLAN (802.1Q)**|  Ek physical link par **tagged** virtual LANs| ek wire par kai logical networks  
**VLAN-aware bridge**|  Bridge jo VLAN tags samajhta hai (per-port VLAN)| trunk/access ports, switch jaisa behaviour  
**TAP**|  Virtual **L2** device (Ethernet frames userspace ko)| VMs (qemu/kvm), VPN (L2)  
**TUN**|  Virtual **L3** device (IP packets userspace ko)| VPNs (OpenVPN, WireGuard-style L3)  
**macvlan**|  Ek physical NIC par kai **MAC** addresses/interfaces| containers ko direct LAN presence  
**ipvlan**|  macvlan jaisa par sab ek MAC share karte hain| jab switch port-security MAC limit kare  
  
### Warm-up
    
    
    ip -br link            # saare links + state
    ip -d link show <dev>  # detailed (type/kind dikhता hai: veth, bridge, bond, vlan...)
    bridge link            # bridge ports
    lsmod | egrep 'bonding|8021q|tun'   # modules loaded?
    

* * *

## 1\. Scenario A — veth pairs (virtual cables)

### 🎯 The Scenario

Bina kisi physical NIC ke, ek laptop par do "machines" banao jo ek **virtual cable** se directly jude hon aur ek dusre ko ping karein. Yeh saare aage ke labs ki neev (foundation) hai.

  * **host1** namespace → IP `192.168.50.1/24`
  * **host2** namespace → IP `192.168.50.2/24`
  * Ek veth pair = unke beech ka "cable".



### 📋 Requirements

  1. Do namespaces, ek veth pair (do sire).
  2. Har sira correct namespace mein, IP assign, link up.
  3. `lo` bhi up karo (warna kuch tools complain karenge).



### ✅ Success Criteria

  * `ip netns exec host1 ping -c2 192.168.50.2` works.
  * `ip -d link show` veth ka peer dikhaye.



### 💡 Hints

**Hint 1 — Soch**

  * veth **hamesha pair** mein banta hai — do ends, ek "cable" ki tarah. Ek end ek namespace mein, doosra dusre mein daal do.
  * Namespace ke andar interface ko alag se **up** \+ **IP** dena padta hai; bahar wale commands `ip netns exec <ns> ...` se chalते hain.

**Hint 2 — Toolbox**

  * Banao: `ip link add <a> type veth peer name <b>`.
  * Move: `ip link set <a> netns <ns>`.
  * Inside ns: `ip netns exec <ns> ip addr add ...`, `... ip link set <dev> up`, `... ip link set lo up`.
  * Verify: `ping`, `ip -d link show`.

**Hint 3 — Skeleton**
    
    
    1. ip netns add host1 ; ip netns add host2
    2. ip link add v1 type veth peer name v2
    3. ip link set v1 netns host1 ; ip link set v2 netns host2
    4. host1: addr 192.168.50.1/24 on v1, up v1, up lo
    5. host2: addr 192.168.50.2/24 on v2, up v2, up lo
    6. ping across
    

Details → Appendix A.

* * *

## 2\. Scenario B — Linux Bridge (software switch)

### 🎯 The Scenario

Ab teen "machines" ko ek **software switch (Linux bridge)** se jodo — jaise ek real switch ke 3 ports par 3 PCs lagे hon. Sab ek hi subnet par, sab ek dusre ko ping kar sakein.

  * **br0** = software switch
  * 3 namespaces **h1/h2/h3** , IPs `10.0.0.1/2/3 /24`
  * Har host ka veth ka ek sira host namespace mein, doosra sira **br0 ka port** banega.



### 📋 Requirements

  1. Ek bridge `br0` banao aur up karo.
  2. 3 veth pairs; host-side namespaces mein, switch-side `br0` ke ports.
  3. Saare hosts ek dusre ko ping karein (full mesh via bridge).
  4. **Bonus:** bridge ka MAC/forwarding table (FDB) dekho.



### ✅ Success Criteria

  * `h1 → ping h2`, `h1 → ping h3` dono works.
  * `bridge fdb show` ya `bridge link` mein ports dikhein, learned MACs dikhein.



### 💡 Hints

**Hint 1 — Soch**

  * Linux bridge ek **L2 switch** hai. Jo interface bridge ka "port" banta hai, uske paas khud IP **nahi** chahiye — woh sirf frames forward karta hai. IP hosts ke andar wale ends par hota hai.
  * Pattern: har host ke liye ek veth pair → ek sira host namespace mein (IP yahaan), doosra sira **bridge se attach** (master = br0).

**Hint 2 — Toolbox**

  * Bridge banao: `ip link add name br0 type bridge` → `ip link set br0 up`.
  * Port attach: `ip link set <veth-end> master br0` → us end ko `up` karo (IP mat do).
  * Host end: namespace mein move + IP + up (Scenario A jaisa).
  * Inspect: `bridge link`, `bridge fdb show`, `ip -d link show br0`.

**Hint 3 — Skeleton**
    
    
    1. br0 banao + up
    2. for each host h1,h2,h3:
         - netns add h<n>
         - veth pair: hN-in (host side) <-> hN-br (bridge side)
         - hN-in -> netns hN ; addr 10.0.0.N/24 ; up ; up lo
         - hN-br -> master br0 ; up
    3. ping mesh ; bridge fdb show
    

Details → Appendix B.

* * *

## 3\. Scenario C — Bridge + STP (loop prevention, on/off)

### 🎯 The Scenario

Do bridges **br0** aur **br1** ko **do** parallel links se jodo (redundancy ke liye). Lekin do parallel L2 links = **loop** = **broadcast storm** (network tabaah). Ab:

  * **Part 1 (STP OFF):** Loop banao aur observe karo storm/duplicate behaviour (controlled way mein — chhota setup).
  * **Part 2 (STP ON):** STP enable karke dekho ki ek redundant link **blocking** state mein chala jaata hai (loop tut jaata hai), aur ek link fail hone par dusra activate ho jaata hai.



### 📋 Requirements

  1. `br0` aur `br1`, do veth pairs se connected (double link → potential loop).
  2. STP OFF rakh kar loop ka effect samjho (ek broadcast/ping se duplicate replies ya high traffic).
  3. STP ON karo dono bridges par; dekho ports ke STP states (forwarding/blocking).
  4. Ek link down karke failover observe karo.



> ⚠️ Loop ko hamesha **isolated lab** (namespaces) mein test karo — kisi production/office switch se mat jodo.

### ✅ Success Criteria

  * STP OFF: loop ka effect dikhe (e.g. `tcpdump` par broadcast flood / duplicate ARP).
  * STP ON: ek port `blocking`/`disabled`, doosra `forwarding`; `bridge link` ya STP state output mein clear.
  * Active link down → blocked link kuch der mein forwarding ban jaaye.



### 💡 Hints

**Hint 1 — Soch**

  * Do bridges ko do cables se jodoge to L2 loop ban jaata hai. STP ka kaam: ek **root bridge** chunना aur redundant paths ko **block** karke ek loop-free tree banana.
  * STP bridge banate waqt ya baad mein enable hota hai. Convergence mein kuch seconds lagते hain (classic STP), isliye failover instant nahi hoga.
  * Effect dekhne ke liye `tcpdump` se broadcast (ARP) traffic observe karna sabse intuitive hai.

**Hint 2 — Toolbox**

  * STP control: bridge banate waqt `ip link add name br0 type bridge stp_state 1` (1=on, 0=off). Ya baad mein: `ip link set br0 type bridge stp_state 1`.
  * Forwarding delay/priority bhi set ho sakta hai: `... type bridge forward_delay <cs> priority <n>`.
  * Port/STP state dekho: `bridge -d link show`, ya `ip -d link show br0` (stp_state), kuch distros par `brctl showstp br0` (legacy `bridge-utils`).
  * Loop observe: `tcpdump -i <port> arp` while pinging broadcast/another host.
  * Link down/up: `ip link set <veth-end> down/up`.

**Hint 3 — Skeleton**
    
    
    1. br0, br1 banao (pehle stp_state 0 -> OFF)
    2. veth pairs x2: (l1a<->l1b) aur (l2a<->l2b)
         l1a->br0, l1b->br1, l2a->br0, l2b->br1   (do parallel links = loop)
    3. attach hosts ek-ek dono bridges par, IPs do, ping/broadcast -> tcpdump se storm dekho
    4. STP ON: ip link set br0 type bridge stp_state 1 (same for br1)
    5. wait convergence -> bridge -d link show -> ek port blocking
    6. forwarding port wala link down karo -> blocked port forwarding banta hai (failover)
    

Details → Appendix C.

* * *

## 4\. Scenario D — VLANs (802.1Q + VLAN-aware bridge)

### 🎯 The Scenario

Ek hi physical link par do logical networks chahiye — **VLAN 10 (Sales)** aur **VLAN 20 (Tech)** — taaki traffic isolated rahe.

Do parts:

  * **Part 1 (802.1Q sub-interfaces):** Ek interface par tagged sub-interfaces `eth0.10` aur `eth0.20` banao; har VLAN apne subnet par. Same VLAN wale baat karein, alag VLAN wale nahi (bina router ke).
  * **Part 2 (VLAN-aware bridge):** Ek bridge ko **VLAN filtering** ke saath chalao — kuch ports **access** (untagged, ek VLAN) aur ek port **trunk** (tagged, multiple VLANs) — bilkul real managed switch jaisa.



### 📋 Requirements

  1. Part 1: `eth0.10` (VLAN 10, e.g. `192.168.10.x/24`) aur `eth0.20` (VLAN 20, `192.168.20.x/24`).
  2. Part 2: VLAN-aware bridge; port1 = access VLAN 10, port2 = access VLAN 20, port3 = trunk (10 & 20 tagged).
  3. Verify: same-VLAN hosts ping karein; cross-VLAN na karein (jab tak router/SVI na ho).



### ✅ Success Criteria

  * `ip -d link show eth0.10` → VLAN id 10 dikhe.
  * VLAN-aware bridge: `bridge vlan show` mein per-port VLAN membership (PVID/tagged) dikhe.
  * Same VLAN ping ✅, cross VLAN ❌.



### 💡 Hints

**Hint 1 — Soch**

  * VLAN = ek physical link par traffic par **tag** lagana (802.1Q). Tagged sub-interface (`eth0.10`) traffic ko VLAN 10 ka tag deता hai.
  * VLAN-aware bridge real switch jaisa hai: har **port** ka apna **PVID** (untagged/access VLAN) ho sakta hai, ya port **trunk** ho (multiple VLANs tagged). Iske liye bridge par **vlan_filtering 1** chahiye.
  * Cross-VLAN communication ke liye L3 routing chahiye — abhi intentionally **nahi** hai (isolation prove karna hai).

**Hint 2 — Toolbox**

  * Module: `modprobe 8021q` (agar zaroori).
  * Sub-interface: `ip link add link eth0 name eth0.10 type vlan id 10` → addr + up.
  * VLAN-aware bridge: `ip link add br0 type bridge vlan_filtering 1`.
  * Per-port VLAN: `bridge vlan add dev <port> vid <id> pvid untagged` (access) vs `bridge vlan add dev <port> vid <id>` (trunk/tagged, repeat for each vid).
  * Inspect: `bridge vlan show`, `ip -d link show <vlanif>`, `tcpdump -e -i <trunk>` (tags dikhenge).

**Hint 3 — Skeleton**
    
    
    PART 1 (sub-interfaces):
      eth0.10 (vlan id 10) addr 192.168.10.1/24
      eth0.20 (vlan id 20) addr 192.168.20.1/24
      (peer end par bhi matching tagged subifs; same vlan -> ping; cross -> fail)
    
    PART 2 (vlan-aware bridge):
      ip link add br0 type bridge vlan_filtering 1 ; up
      attach port1,port2,port3 (master br0)
      bridge vlan add dev port1 vid 10 pvid untagged   # access vlan 10
      bridge vlan add dev port2 vid 20 pvid untagged   # access vlan 20
      bridge vlan add dev port3 vid 10 ; bridge vlan add dev port3 vid 20   # trunk
      bridge vlan show
    

Details → Appendix D.

* * *

## 5\. Scenario E — Bonding: active-backup (failover)

### 🎯 The Scenario

Server ke do NICs hain (lab mein do veth/dummy interfaces). Inhe ek **bond (bond0)** mein jodo **active-backup** mode mein — ek active rahe, doosra standby. Active link fail ho to traffic bina drop ke standby par switch ho jaaye (high availability).

### 📋 Requirements

  1. `bond0` mode **active-backup** , do slave interfaces.
  2. bond0 par ek IP, ping chalता rahe.
  3. Active slave ko down karo → bond automatically dusre slave par switch kare, ping (mostly) continue rahe.
  4. **Bonus:** miimon (link monitoring interval) set karo.



> Lab mein "real NIC failure" ke liye do veth pairs (har bond slave ek veth ka ek sira) use kar sakte ho, doosra sira ek bridge/peer namespace par — taaki down/up se failover trigger ho.

### ✅ Success Criteria

  * `/proc/net/bonding/bond0` mode = active-backup, currently active slave dikhe.
  * Active slave `down` → active slave field badal jaaye; `ping` minimal/no loss ke saath continue.



### 💡 Hints

**Hint 1 — Soch**

  * Bond = kai physical interfaces ko ek **logical interface (bond0)** banata hai. IP bond0 par jaata hai, slaves par nahi.
  * **active-backup** : ek hi slave active, baaki standby. Switch par koi special config nahi chahiye (LACP ke ulٹ). Failover ke liye bond ko link monitor karna aata ho (miimon).
  * Slaves bond mein add karne se pehle unhe **down** karna padta hai usually, phir master set hota hai.

**Hint 2 — Toolbox**

  * Module: `modprobe bonding`.
  * Banao: `ip link add bond0 type bond mode active-backup` (ya `miimon 100`).
  * Slave add: slave `down` → `ip link set <slaveX> master bond0` → up bond0.
  * IP: `ip addr add ... dev bond0` ; `ip link set bond0 up`.
  * Status: `cat /proc/net/bonding/bond0`.
  * Failover test: `ip link set <active-slave> down` while `ping` running.
  * (nmcli alt: `nmcli con add type bond ... bond.options "mode=active-backup,miimon=100"`.)

**Hint 3 — Skeleton**
    
    
    1. modprobe bonding
    2. ip link add bond0 type bond mode active-backup miimon 100
    3. for slave in s1 s2: ip link set $slave down ; ip link set $slave master bond0
    4. ip addr add 10.20.0.1/24 dev bond0 ; ip link set bond0 up
    5. cat /proc/net/bonding/bond0   (note active slave)
    6. start ping; ip link set <active-slave> down; watch failover
    

Details → Appendix E.

* * *

## 6\. Scenario F — Bonding: balance-rr & 802.3ad/LACP

### 🎯 The Scenario

Ab redundancy se aage — **throughput aggregation**. Do modes try karo:

  * **(F1) balance-rr (mode 0):** packets round-robin dono slaves par — simple aggregation (switch support optional, lab-friendly).
  * **(F2) 802.3ad / LACP (mode 4):** industry-standard link aggregation jisme **switch ko bhi LACP** chalana padta hai (LAG/port-channel). Negotiation hota hai.



### 📋 Requirements

  1. F1: bond0 mode `balance-rr`, dono slaves active; traffic dono par distribute dikhe.
  2. F2: bond0 mode `802.3ad`, ek LACP rate/hash policy set; samajh lo ki yeh **dono ends** (server + switch) ki sehmati maangta hai.
  3. Verify slave activity / bond state.



### ✅ Success Criteria

  * balance-rr: `/proc/net/bonding/bond0` dono slaves "up"; `tcpdump` par traffic dono interfaces par.
  * 802.3ad: bonding file mein **Aggregator** info, LACP partner/actor details (lab switch ke bina partner negotiate nahi karega — yeh samjho).



### 💡 Hints

**Hint 1 — Soch**

  * **balance-rr** sabse simple aggregation hai — packets baari-baari slaves par. Out-of-order packet ka risk hota hai (TCP ko thoda pasand nahi), par lab demo ke liye easy.
  * **802.3ad (LACP)** "proper" link aggregation hai: server aur switch dono LACP frames exchange karke aggregator banate hain. Iska matlab — sirf server par config kaafi nahi, **switch side LAG** bhi chahiye. Bina switch ke aap config dekh sakte ho par full negotiation nahi hoga.
  * Traffic kis slave par jaaye, yeh **xmit_hash_policy** decide karta hai (layer2 / layer2+3 / layer3+4).

**Hint 2 — Toolbox**

  * balance-rr: `ip link add bond0 type bond mode balance-rr miimon 100`.
  * 802.3ad: `ip link add bond0 type bond mode 802.3ad miimon 100 lacp_rate fast xmit_hash_policy layer3+4`.
  * Slave add same as Scenario E (down → master → up).
  * Inspect: `cat /proc/net/bonding/bond0` (Aggregator ID, partner MAC, per-slave state).
  * Observe distribution: generate traffic (multiple flows) + `tcpdump -i <slave>` on each.

**Hint 3 — Skeleton**
    
    
    F1 (balance-rr):
      ip link add bond0 type bond mode balance-rr miimon 100
      add 2 slaves (down->master->up) ; addr on bond0 ; up
      cat /proc/net/bonding/bond0 ; tcpdump both slaves while sending traffic
    
    F2 (802.3ad):
      ip link add bond0 type bond mode 802.3ad miimon 100 lacp_rate fast xmit_hash_policy layer3+4
      same slave attach
      cat /proc/net/bonding/bond0 -> Aggregator / LACP actor/partner
      (note: full LACP needs switch-side LAG)
    

Details → Appendix F.

* * *

## 7\. Scenario G — TAP & TUN devices

### 🎯 The Scenario

Virtual interfaces jinka doosra sira **userspace program** hota hai:

  * **(G1) TAP (Layer 2):** ek `tap0` banao, use ek bridge se jodo (jaise VM ka virtual NIC bridge se judta hai). Samjho ki yeh **Ethernet frames** carry karta hai.
  * **(G2) TUN (Layer 3):** ek `tun0` banao, IP do, aur dekho ki yeh **IP packets** carry karta hai (VPNs is par bante hain). Ek chhota program/`socat`/`ping` se behaviour observe karo.



### 📋 Requirements

  1. TAP: `tap0` create + bridge `br0` ke port ke roop mein add. (Frames flow karne ke liye normally ek userspace process—jaise qemu/openvpn—tap ko open karta hai.)
  2. TUN: `tun0` create + IP/route assign + up. Ping karke dekho packets tun par aate hain (e.g. `tcpdump -i tun0`).
  3. Difference clearly samjho: TAP = L2 (MAC/frames), TUN = L3 (IP/packets).



### ✅ Success Criteria

  * `ip -d link show tap0` → kind = tun, mode **tap** ; bridge mein attached.
  * `ip -d link show tun0` → mode **tun** ; `tcpdump -i tun0` par routed IP packets dikhein.



### 💡 Hints

**Hint 1 — Soch**

  * TAP aur TUN dono ek "virtual NIC" hain jiska peer ek **userspace app** hai. Antar layer ka hai: **TAP = L2** (poore Ethernet frames), **TUN = L3** (sirf IP packets, no Ethernet header).
  * TAP ko aap bridge mein daalte ho (VM NIC pattern). TUN ko aap IP/route deते ho aur routing se traffic usme bhejte ho.
  * Bina userspace process ke device "persistent" ban sakta hai par traffic ka doosra end koi process hold karega tabhi flow complete hoga — observe karne ke liye `tcpdump` \+ routed ping kaafi hai.

**Hint 2 — Toolbox**

  * Module: `modprobe tun`.
  * Create persistent: `ip tuntap add dev tap0 mode tap` / `ip tuntap add dev tun0 mode tun`.
  * TAP→bridge: `ip link set tap0 master br0` ; up.
  * TUN: `ip addr add 10.99.0.1/24 dev tun0` ; `ip link set tun0 up`.
  * Observe: `ip -d link show <dev>`, `tcpdump -i tun0`, `ping -I tun0 ...` / route a subnet to tun0.
  * (Real world: openvpn/qemu/socat opens the device fd.)

**Hint 3 — Skeleton**
    
    
    G1 TAP (L2):
      modprobe tun
      ip tuntap add dev tap0 mode tap
      ip link set tap0 master br0 ; ip link set tap0 up
      ip -d link show tap0   (kind tun, tap mode) ; bridge link
    
    G2 TUN (L3):
      ip tuntap add dev tun0 mode tun
      ip addr add 10.99.0.1/24 dev tun0 ; ip link set tun0 up
      tcpdump -i tun0 &  ; ping -c2 10.99.0.2  (observe packets, no ARP/L2)
    

Details → Appendix G.

* * *

## 8\. Scenario H (Bonus) — macvlan & ipvlan

### 🎯 The Scenario

Ek physical NIC par "extra" interfaces banao jinki **apni LAN presence** ho — containers/VMs ko alag identity dene ke do tareeke:

  * **(H1) macvlan:** parent NIC par naye interfaces, **alag MAC** addresses ke saath.
  * **(H2) ipvlan:** similar, par sab interfaces parent ka **same MAC** share karte hain (jab switch MAC-per-port limit lagaye).



### 📋 Requirements

  1. macvlan child(s) banao (mode `bridge`), IP do, samjho ki har ka apna MAC hai.
  2. ipvlan child(s) banao (mode `l2`), dekho sab same MAC share karte hain.
  3. Antar samjho: kab macvlan, kab ipvlan.



### ✅ Success Criteria

  * `ip -d link show <macvlan-if>` → kind macvlan, **alag** MAC.
  * `ip -d link show <ipvlan-if>` → kind ipvlan, parent **jaisa same** MAC.



### 💡 Hints

**Hint 1 — Soch**

  * Dono ek parent NIC ko "share" karne ke tareeke hain bina bridge banaye. **macvlan** = har child apna MAC (switch ko kai MAC dikhenge). **ipvlan** = sab ek MAC share (switch port-security friendly), differentiation L2/L3 par hota hai.
  * Note: by default host (parent) aur macvlan child aapas mein directly baat nahi kar paate (security feature) — yeh expected behaviour hai.

**Hint 2 — Toolbox**

  * macvlan: `ip link add <name> link <parent> type macvlan mode bridge` → addr + up.
  * ipvlan: `ip link add <name> link <parent> type ipvlan mode l2` → addr + up.
  * Compare MACs: `ip -d link show <name>` (macvlan = naya MAC; ipvlan = parent ka MAC).

**Hint 3 — Skeleton**
    
    
    macvlan:
      ip link add mv0 link eth0 type macvlan mode bridge
      ip addr add 10.0.0.51/24 dev mv0 ; ip link set mv0 up ; ip -d link show mv0
    
    ipvlan:
      ip link add iv0 link eth0 type ipvlan mode l2
      ip addr add 10.0.0.61/24 dev iv0 ; ip link set iv0 up ; ip -d link show iv0
      (compare MACs)
    

Details → Appendix H.

* * *

## 9\. Capstone — Bonded uplink + VLAN-aware bridge

### 🎯 The Challenge

Ek realistic server/hypervisor networking banao, sab tukde jod kar:
    
    
             +--------------------------- Linux Host ---------------------------+
      NIC1 --+\                                                                  |
              ) bond0 (active-backup / 802.3ad)                                  |
      NIC2 --+/        |                                                         |
                       | (trunk, tagged VLAN 10 & 20)                            |
                  [ VLAN-aware bridge br0, vlan_filtering 1 ]                     |
                       |                |                |                        |
                  port VLAN10      port VLAN20      tap0 (VM NIC, access VLAN10)  |
                  (h1 access)      (h2 access)                                    |
             +-------------------------------------------------------------------+
    

### Goals

  1. **bond0** : do interfaces, ek HA mode (active-backup ya 802.3ad).
  2. bond0 ko **VLAN-aware bridge** br0 ka **trunk** port banao (VLAN 10 & 20 tagged).
  3. Do access ports (VLAN 10 & VLAN 20) par hosts; ek **tap0** (VM-style) access VLAN 10 par.
  4. Same VLAN ping ✅, cross VLAN ❌ (no router).
  5. Failover test: bond ka active slave down → connectivity bani rahe.



### Design questions (khud socho)

  1. bond0 ko bridge port banate waqt IP kahaan jaayega — bond0 par, br0 par, ya VLAN sub-interface par? Kyun?
  2. VLAN-aware bridge vs alag-alag VLAN sub-interfaces + plain bridges — kab kya behtar?
  3. STP on this bridge — zaroori hai ya nahi (single uplink bond)? Trade-off?
  4. Reboot persist: kaunse pieces Netplan/nmcli mein declare karne padenge (bond options, bridge vlan_filtering, per-port vlans, tap)?



> Implement karo, phir `bridge vlan show`, `cat /proc/net/bonding/bond0`, `tcpdump -e -i bond0` (tags dekho), aur ping matrix se prove karo.

### Verify toolbox
    
    
    ip -br link ; ip -d link show br0 ; bridge vlan show
    cat /proc/net/bonding/bond0
    tcpdump -e -i bond0 vlan          # tagged frames on trunk
    

* * *

## 10\. Appendix: Solution Sketches (spoilers!)

> ⚠️ Pehle khud karo. Yeh condensed sketches hain — samajh kar likho, ratta nahi.

**Appendix A — veth**
    
    
    ip netns add host1 ; ip netns add host2
    ip link add v1 type veth peer name v2
    ip link set v1 netns host1 ; ip link set v2 netns host2
    ip netns exec host1 sh -c 'ip addr add 192.168.50.1/24 dev v1; ip link set v1 up; ip link set lo up'
    ip netns exec host2 sh -c 'ip addr add 192.168.50.2/24 dev v2; ip link set v2 up; ip link set lo up'
    ip netns exec host1 ping -c2 192.168.50.2
    

**Appendix B — Linux bridge**
    
    
    ip link add name br0 type bridge ; ip link set br0 up
    for n in 1 2 3; do
      ip netns add h$n
      ip link add h$n-in type veth peer name h$n-br
      ip link set h$n-in netns h$n
      ip netns exec h$n sh -c "ip addr add 10.0.0.$n/24 dev h$n-in; ip link set h$n-in up; ip link set lo up"
      ip link set h$n-br master br0 ; ip link set h$n-br up
    done
    ip netns exec h1 ping -c2 10.0.0.2 ; bridge fdb show
    

**Appendix C — Bridge + STP**
    
    
    # OFF first
    ip link add br0 type bridge stp_state 0 ; ip link add br1 type bridge stp_state 0
    ip link set br0 up ; ip link set br1 up
    ip link add l1a type veth peer name l1b ; ip link add l2a type veth peer name l2b
    ip link set l1a master br0 ; ip link set l1b master br1
    ip link set l2a master br0 ; ip link set l2b master br1
    for i in l1a l1b l2a l2b; do ip link set $i up; done
    # attach a host to each bridge, ping/broadcast, tcpdump -i l1a arp  -> storm
    # Turn STP ON
    ip link set br0 type bridge stp_state 1 ; ip link set br1 type bridge stp_state 1
    sleep 30 ; bridge -d link show     # one port blocking, one forwarding
    # failover: ip link set <forwarding-port> down ; sleep 30 ; recheck
    

**Appendix D — VLANs**
    
    
    # Part 1: 802.1Q subifs
    modprobe 8021q
    ip link add link eth0 name eth0.10 type vlan id 10
    ip link add link eth0 name eth0.20 type vlan id 20
    ip addr add 192.168.10.1/24 dev eth0.10 ; ip link set eth0.10 up
    ip addr add 192.168.20.1/24 dev eth0.20 ; ip link set eth0.20 up
    ip -d link show eth0.10
    
    # Part 2: VLAN-aware bridge
    ip link add br0 type bridge vlan_filtering 1 ; ip link set br0 up
    for p in port1 port2 port3; do ip link set $p master br0 ; ip link set $p up ; done
    bridge vlan add dev port1 vid 10 pvid untagged    # access vlan 10
    bridge vlan add dev port2 vid 20 pvid untagged    # access vlan 20
    bridge vlan add dev port3 vid 10 ; bridge vlan add dev port3 vid 20   # trunk
    bridge vlan show
    

**Appendix E — Bond active-backup**
    
    
    modprobe bonding
    ip link add bond0 type bond mode active-backup miimon 100
    ip link set s1 down ; ip link set s1 master bond0
    ip link set s2 down ; ip link set s2 master bond0
    ip addr add 10.20.0.1/24 dev bond0 ; ip link set bond0 up
    cat /proc/net/bonding/bond0           # note "Currently Active Slave"
    # test: ping running; ip link set <active-slave> down -> active slave switches
    

**Appendix F — Bond balance-rr / 802.3ad**
    
    
    # balance-rr
    ip link add bond0 type bond mode balance-rr miimon 100
    # 802.3ad (LACP)
    ip link add bond0 type bond mode 802.3ad miimon 100 lacp_rate fast xmit_hash_policy layer3+4
    # attach slaves: set down -> master bond0 ; addr on bond0 ; up
    cat /proc/net/bonding/bond0   # rr: both up; 802.3ad: Aggregator + actor/partner (needs switch LAG for full negotiation)
    

**Appendix G — TAP / TUN**
    
    
    modprobe tun
    # TAP (L2) into bridge
    ip tuntap add dev tap0 mode tap
    ip link set tap0 master br0 ; ip link set tap0 up ; ip -d link show tap0
    # TUN (L3)
    ip tuntap add dev tun0 mode tun
    ip addr add 10.99.0.1/24 dev tun0 ; ip link set tun0 up
    tcpdump -i tun0 &  # then route/ping 10.99.0.0/24 to observe IP packets (no L2 header)
    

**Appendix H — macvlan / ipvlan**
    
    
    ip link add mv0 link eth0 type macvlan mode bridge ; ip addr add 10.0.0.51/24 dev mv0 ; ip link set mv0 up
    ip link add iv0 link eth0 type ipvlan mode l2     ; ip addr add 10.0.0.61/24 dev iv0 ; ip link set iv0 up
    ip -d link show mv0   # macvlan: new MAC
    ip -d link show iv0   # ipvlan: same MAC as eth0
    

* * *

## 11\. Reference Links

> Offline-likha hai — links verify kar lein.

  * iproute2 `ip-link` (link types) — https://man7.org/linux/man-pages/man8/ip-link.8.html
  * `bridge` command (FDB/VLAN/STP) — https://man7.org/linux/man-pages/man8/bridge.8.html
  * Kernel: Linux Bridge — https://www.kernel.org/doc/html/latest/networking/bridge.html
  * Kernel: Bonding (all modes explained) — https://www.kernel.org/doc/Documentation/networking/bonding.txt
  * Kernel: TUN/TAP — https://www.kernel.org/doc/html/latest/networking/tuntap.html
  * VLAN-aware bridge (802.1Q) — https://wiki.nftables.org/ (general) · https://developers.redhat.com/blog/2017/09/14/vlan-filter-support-on-bridge
  * macvlan vs ipvlan — https://docs.kernel.org/networking/ipvlan.html
  * Ubuntu Netplan (bonds/bridges/vlans) — https://netplan.readthedocs.io/
  * Rocky/RHEL nmcli networking — https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/9/html/configuring_and_managing_networking/index
  * ArchWiki Network bridge — https://wiki.archlinux.org/title/Network_bridge
  * ArchWiki Network bonding — https://wiki.archlinux.org/title/Network_bonding



* * *

_veth se shuru karo (foundation), phir bridge → STP → VLAN → bond → tap/tun → macvlan/ipvlan. Har interface ko`ip -d link show` se "kind" verify karte raho. Keyboard par banao, samjho, todo, fir banao. 🧠🛠️_
