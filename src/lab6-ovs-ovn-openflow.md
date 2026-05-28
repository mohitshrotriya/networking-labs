# Lab 6 — Open vSwitch, OVN, OpenFlow/NetFlow (+ VLANs, Bonds/LACP, Bandwidth) — Scenario & Hints Edition (Hinglish)

> Series ka Lab 6: **Open vSwitch (OVS)** ke saath programmable switching — **VLANs, bonds + LACP, OpenFlow rules, NetFlow/sFlow export, bandwidth regulation (QoS)** , aur **OVN** (logical networking). tcpdump throughout. Plus chhota chaos/troubleshooting.
> 
> Format: 🎯 scenario → 📋 requirements → ✅ success criteria → 💡 progressive hints (collapsible). End mein **Appendix: Solution Sketches** \+ instructor fault scripts.

* * *

## Table of Contents

  0. Setup, Concepts & Tools
  1. Scenario A — OVS bridge + ports (software switch)
  2. Scenario B — VLANs on OVS (access & trunk)
  3. Scenario C — OVS Bonds + LACP
  4. Scenario D — OpenFlow rules (ovs-ofctl)
  5. Scenario E — NetFlow / sFlow export
  6. Scenario F — Bandwidth regulation (policing & QoS/HTB)
  7. Scenario G — OVN (logical switches & routers)
  8. Scenario H — Chaos! Troubleshooting
  9. Appendix: Solution Sketches (spoilers!)
  10. Appendix Z: Instructor Fault Scripts
  11. Reference Links



* * *

## 0\. Setup, Concepts & Tools

### Concept: OVS kya hai?

**Open vSwitch** ek production-grade **software switch** hai jo plain Linux bridge se aage jaata hai: VLANs, bonds/LACP, **OpenFlow** (programmable forwarding), tunneling (VXLAN/Geneve/GRE), QoS, aur flow export (NetFlow/sFlow/IPFIX). **OVN** OVS ke upar ek **logical networking** layer hai (logical switches/routers, jaise SDN controller) — mostly OpenStack/Kubernetes mein.

Layer| Tool  
---|---  
OVS config DB (ports/bridges/VLANs/bonds/QoS)| `ovs-vsctl`  
OpenFlow flows| `ovs-ofctl`  
Runtime/debug (bond/lacp/fdb)| `ovs-appctl`  
OVN northbound (logical)| `ovn-nbctl`  
OVN southbound (physical bindings)| `ovn-sbctl`  
Packet capture| `tcpdump`  
  
### Install
    
    
    # Ubuntu
    sudo apt install -y openvswitch-switch openvswitch-common tcpdump iproute2
    # (OVN) sudo apt install -y ovn-central ovn-host
    # Rocky (EPEL/RDO/CentOS NFV repo)
    sudo dnf install -y openvswitch tcpdump iproute
    sudo systemctl enable --now openvswitch
    

### Topology pattern (namespaces as "hosts")

Hum OVS bridge `br0` banayenge aur "hosts" (namespaces) ko veth se attach karenge — ek sira namespace mein (IP), doosra OVS port.
    
    
     [h1 10.0.0.1] veth   ┌──────── OVS br0 ────────┐   veth [h2 10.0.0.2]
                          │  (programmable switch)  │
     [h3 10.0.0.3] veth   └─────────────────────────┘   veth [h4 ...]
    

**Helper to attach a namespace host to an OVS bridge:**
    
    
    add_host(){ ns=$1; ip=$2; br=$3;
      sudo ip netns add $ns
      sudo ip link add ${ns}-in type veth peer name ${ns}-ovs
      sudo ip link set ${ns}-in netns $ns
      sudo ip netns exec $ns sh -c "ip addr add $ip dev ${ns}-in; ip link set ${ns}-in up; ip link set lo up"
      sudo ovs-vsctl add-port $br ${ns}-ovs
      sudo ip link set ${ns}-ovs up
    }
    # usage: sudo ovs-vsctl add-br br0; add_host h1 10.0.0.1/24 br0; add_host h2 10.0.0.2/24 br0
    

> **tcpdump tip:** OVS ports bhi normal Linux interfaces hain — `tcpdump -ni <port-name>` chalega. Internal bridge port: `tcpdump -ni br0`.

* * *

## 1\. Scenario A — OVS bridge + ports (software switch)

### 🎯 The Scenario

Ek OVS bridge `br0` banao, do hosts (h1, h2) attach karo, aur basic L2 connectivity prove karo. OVS ka config DB explore karo.

### 📋 Requirements

  1. `br0` create; h1/h2 veth se attach (same subnet).
  2. h1 ↔ h2 ping.
  3. OVS DB inspect: bridges, ports, MAC table.



### ✅ Success Criteria

  * `ovs-vsctl show` mein br0 + ports.
  * `h1 ping h2` ✅.
  * `ovs-appctl fdb/show br0` mein learned MACs.



### 💡 Hints

**Hint 1 — Soch**

  * OVS bridge ek L2 switch hai (Linux bridge jaisa, par feature-rich). Ports add karke MAC learning automatically hota hai.
  * Host ka IP veth ke **namespace-side** par; OVS-side port ko sirf bridge mein add karte hain (IP nahi).

**Hint 2 — Toolbox**

  * `ovs-vsctl add-br br0`, `ovs-vsctl add-port br0 <port>`, `ovs-vsctl show`, `ovs-vsctl list-ports br0`.
  * MAC table: `ovs-appctl fdb/show br0`.
  * Use Section 0 ka `add_host` helper.

**Hint 3 — Skeleton**
    
    
    ovs-vsctl add-br br0
    add_host h1 10.0.0.1/24 br0
    add_host h2 10.0.0.2/24 br0
    ip netns exec h1 ping -c3 10.0.0.2
    ovs-vsctl show ; ovs-appctl fdb/show br0
    

Details → Appendix A.

* * *

## 2\. Scenario B — VLANs on OVS (access & trunk)

### 🎯 The Scenario

Real switch jaisa VLAN behaviour: h1/h2 ko **VLAN 10** , h3/h4 ko **VLAN 20** (access ports). Same VLAN baat kare, alag VLAN nahi. Ek **trunk** port banao jo dono VLANs tagged carry kare.

### 📋 Requirements

  1. Access ports: `tag=10` (h1,h2), `tag=20` (h3,h4).
  2. Same VLAN ping ✅, cross VLAN ❌.
  3. Ek trunk port: `trunks=10,20`.



### ✅ Success Criteria

  * `ovs-vsctl show` mein tags/trunks.
  * h1↔h2 ✅, h1↔h3 ❌.
  * Trunk port par tcpdump `-e` se 802.1Q tags dikhein.



### 💡 Hints

**Hint 1 — Soch**

  * OVS port par **`tag=<vid>`** = access port (untagged, ek VLAN). **`trunks=<list>`** = trunk (tagged, multiple VLANs).
  * Cross-VLAN ke liye L3 router chahiye — abhi nahi (isolation prove karna hai).

**Hint 2 — Toolbox**

  * Access: `ovs-vsctl set port <port> tag=10`.
  * Trunk: `ovs-vsctl set port <trunkport> trunks=10,20`.
  * Verify: `ovs-vsctl show`, `tcpdump -e -ni <trunk> vlan`.

**Hint 3 — Skeleton**
    
    
    ovs-vsctl set port h1-ovs tag=10 ; ovs-vsctl set port h2-ovs tag=10
    ovs-vsctl set port h3-ovs tag=20 ; ovs-vsctl set port h4-ovs tag=20
    ip netns exec h1 ping -c2 10.0.0.2     # same VLAN OK
    ip netns exec h1 ping -c2 10.0.0.3     # cross VLAN FAIL
    # trunk: ovs-vsctl set port <trunk> trunks=10,20
    

Details → Appendix B.

* * *

## 3\. Scenario C — OVS Bonds + LACP

### 🎯 The Scenario

OVS par ek **bond** banao do interfaces se. Pehle simple (`balance-slb`, no LACP), phir **LACP** (`lacp=active`). LACP ke liye partner chahiye — hum **do OVS bridges back-to-back** (do veth pairs) se LACP negotiate karayenge (switch ke bina, jaise pichle bond lab mein Linux bonds back-to-back).

### 📋 Requirements

  1. Bond0 = if1+if2 on br0; `bond_mode=balance-slb` ya `active-backup`.
  2. **LACP:** dono bridges par `lacp=active`, do veth pairs se jude; LACP negotiate ho.
  3. Verify bond + LACP state.



### ✅ Success Criteria

  * `ovs-appctl bond/show bond0` → members up, active.
  * `ovs-appctl lacp/show bond0` → LACP **negotiated** (partner details), status "current".
  * Ek member down → traffic dusre par (failover).



### 💡 Hints

**Hint 1 — Soch**

  * OVS bond multiple interfaces ko ek logical port banata hai. `bond_mode`: `balance-slb` (source-MAC hash, no switch config), `balance-tcp` (needs LACP), `active-backup`.
  * **LACP partner chahiye:** physical switch _ya_ doosra OVS bridge. Lab mein br0↔br1 do veth pairs se jodo, dono par `lacp=active` → negotiate ho jaata hai.

**Hint 2 — Toolbox**

  * Create bond: `ovs-vsctl add-bond br0 bond0 if1 if2 lacp=active bond_mode=balance-tcp`.
  * Inspect: `ovs-appctl bond/show bond0`, `ovs-appctl lacp/show bond0`.
  * Back-to-back: br0 (if1,if2) ↔ br1 (if3,if4) via 2 veth pairs; bond on each, `lacp=active` both.
  * Failover: `ip link set <member> down`.

**Hint 3 — Skeleton**
    
    
    ovs-vsctl add-br br0 ; ovs-vsctl add-br br1
    # 2 veth pairs as the two "links"
    ip link add l1a type veth peer name l1b ; ip link add l2a type veth peer name l2b
    for i in l1a l1b l2a l2b; do ip link set $i up; done
    ovs-vsctl add-bond br0 bondA l1a l2a lacp=active bond_mode=balance-tcp
    ovs-vsctl add-bond br1 bondB l1b l2b lacp=active bond_mode=balance-tcp
    sleep 5
    ovs-appctl lacp/show bondA      # negotiated? partner present?
    ovs-appctl bond/show bondA
    

Details → Appendix C.

* * *

## 4\. Scenario D — OpenFlow rules (ovs-ofctl)

### 🎯 The Scenario

OVS ki asli power: **OpenFlow** se forwarding ko programmatically control karo. br0 ko OpenFlow13 par set karo, normal learning ko replace karke explicit flows likho — e.g. port 1 ↔ port 2 forward, aur ek port se aane wale traffic ko drop ya redirect karo.

### 📋 Requirements

  1. `br0` protocols=OpenFlow13.
  2. Explicit flows: in_port=1 → output:2, in_port=2 → output:1.
  3. Ek match-based rule: e.g. ICMP drop on a port, ya redirect by dst IP.
  4. `dump-flows` se counters dekho.



### ✅ Success Criteria

  * `ovs-ofctl -O OpenFlow13 dump-flows br0` mein aapke flows + packet counters.
  * Explicit forwarding kaam kare; match rule ka effect (e.g. ICMP blocked) dikhe.



### 💡 Hints

**Hint 1 — Soch**

  * OpenFlow = **match → action** rules. Match: in_port, eth/ip/tcp fields, vlan. Actions: output:, drop, mod fields, normal, controller.
  * Default `NORMAL` action = L2 learning switch. Aap explicit flows likh kar control le sakte ho (priority matters — higher first).
  * `in_port` numbers `ovs-ofctl show br0` se milte hain (OFPort).

**Hint 2 — Toolbox**

  * Protocol: `ovs-vsctl set bridge br0 protocols=OpenFlow13`.
  * Port numbers: `ovs-ofctl -O OpenFlow13 show br0`.
  * Add flow: `ovs-ofctl -O OpenFlow13 add-flow br0 "priority=100,in_port=1,actions=output:2"`.
  * Match example: `"priority=200,icmp,in_port=1,actions=drop"`, or `"ip,nw_dst=10.0.0.2,actions=output:2"`.
  * Dump/del: `dump-flows br0`, `del-flows br0`.

**Hint 3 — Skeleton**
    
    
    ovs-vsctl set bridge br0 protocols=OpenFlow13
    ovs-ofctl -O OpenFlow13 show br0                       # note port numbers
    ovs-ofctl -O OpenFlow13 del-flows br0
    ovs-ofctl -O OpenFlow13 add-flow br0 "priority=100,in_port=1,actions=output:2"
    ovs-ofctl -O OpenFlow13 add-flow br0 "priority=100,in_port=2,actions=output:1"
    ovs-ofctl -O OpenFlow13 add-flow br0 "priority=200,icmp,in_port=1,actions=drop"
    ovs-ofctl -O OpenFlow13 dump-flows br0                 # counters
    

Details → Appendix D.

* * *

## 5\. Scenario E — NetFlow / sFlow export

### 🎯 The Scenario

br0 par traffic ka **flow telemetry** export karo — NetFlow (ya sFlow) ek collector ko bhejo. Collector na ho to `tcpdump` se export packets observe karo.

### 📋 Requirements

  1. br0 par NetFlow target set (e.g. `127.0.0.1:2055`).
  2. Traffic generate; collector (nfdump/`nfcapd`) ya tcpdump se flows observe.
  3. **Bonus:** sFlow bhi try karo (sampling-based).



### ✅ Success Criteria

  * `ovs-vsctl list netflow` mein config.
  * `tcpdump -ni lo udp port 2055` par NetFlow export packets.
  * (collector) flows ki list/aggregation.



### 💡 Hints

**Hint 1 — Soch**

  * NetFlow/IPFIX **per-flow records** export karta hai (src/dst/port/bytes); sFlow **sampled packets + counters**. Dono ek **collector** ko UDP par bhejte hain.
  * OVS DB mein bridge ke saath ek NetFlow/sFlow record associate karte ho.

**Hint 2 — Toolbox**

  * NetFlow: `ovs-vsctl -- set Bridge br0 netflow=@nf -- --id=@nf create NetFlow targets=\"127.0.0.1:2055\" active-timeout=30`.
  * sFlow: `ovs-vsctl -- --id=@s create sFlow agent=lo target=\"127.0.0.1:6343\" sampling=64 polling=10 -- set bridge br0 sflow=@s`.
  * Observe: `tcpdump -ni lo udp port 2055` (NetFlow) / `udp port 6343` (sFlow).
  * Collector: `nfcapd -p 2055 -l /tmp/nf` then `nfdump -R /tmp/nf`.

**Hint 3 — Skeleton**
    
    
    ovs-vsctl -- set Bridge br0 netflow=@nf -- --id=@nf create NetFlow targets=\"127.0.0.1:2055\" active-timeout=30
    tcpdump -ni lo udp port 2055 &        # observe exports
    ip netns exec h1 ping -c20 10.0.0.2   # generate flows
    ovs-vsctl list netflow
    # cleanup: ovs-vsctl clear Bridge br0 netflow
    

Details → Appendix E.

* * *

## 6\. Scenario F — Bandwidth regulation (policing & QoS/HTB)

### 🎯 The Scenario

OVS par bandwidth control do tareeke se:

  * **(F1) Ingress policing:** ek port par incoming rate cap (simple, hard limit).
  * **(F2) Egress QoS (HTB queues):** ek port par HTB qos with queues — alag traffic ko alag rate (per-queue), jaise Lab 4 ka tc HTB par OVS-native.



### 📋 Requirements

  1. F1: ek port par `ingress_policing_rate`/`burst` set; iperf/ping se rate verify.
  2. F2: ek port par `linux-htb` QoS + queues (e.g. max-rate 5mbit aur 50mbit), flows ko queues par map.
  3. Before/after measure.



### ✅ Success Criteria

  * Ingress policing ke baad measured rate ~cap.
  * QoS queues alag rates enforce karein (per-queue stats).



### 💡 Hints

**Hint 1 — Soch**

  * **Ingress policing** = incoming traffic ko drop-on-exceed (rate+burst), simple par bursty.
  * **Egress QoS** OVS `linux-htb` ke through queues banata hai (Lab 4 ke HTB jaisa). Flows ko queue par bhejne ke liye OpenFlow action `set_queue` ya port default queue.

**Hint 2 — Toolbox**

  * Ingress policing: `ovs-vsctl set interface <port> ingress_policing_rate=5000 ingress_policing_burst=500` (kbps).
  * QoS HTB: `ovs-vsctl set port <port> qos=@newqos -- --id=@newqos create qos type=linux-htb other-config:max-rate=100000000 queues:0=@q0 queues:1=@q1 -- --id=@q0 create queue other-config:max-rate=5000000 -- --id=@q1 create queue other-config:max-rate=50000000`.
  * Map a flow to queue: OpenFlow `actions=set_queue:1,output:<port>`.
  * Measure: `iperf3` (Lab 4), `ovs-vsctl list queue`.

**Hint 3 — Skeleton**
    
    
    # F1 ingress policing (cap ~5mbit)
    ovs-vsctl set interface h1-ovs ingress_policing_rate=5000 ingress_policing_burst=500
    ip netns exec h1 iperf3 -c 10.0.0.2     # ~5 mbit
    ovs-vsctl set interface h1-ovs ingress_policing_rate=0   # remove
    
    # F2 egress HTB queues
    ovs-vsctl set port h2-ovs qos=@q -- --id=@q create qos type=linux-htb \
      other-config:max-rate=100000000 queues:0=@q0 queues:1=@q1 \
      -- --id=@q0 create queue other-config:max-rate=5000000 \
      -- --id=@q1 create queue other-config:max-rate=50000000
    # direct a flow to fast/slow queue via OpenFlow set_queue
    

Details → Appendix F.

* * *

## 7\. Scenario G — OVN (logical switches & routers)

### 🎯 The Scenario

**OVN** se ek **logical network** banao jo physical OVS se decoupled ho: ek logical switch (`ls1`) do logical ports ke saath, aur ek logical router (`lr1`) do logical switches ko jodne ke liye. (Single-node lab; OVN advanced hai.)

### 📋 Requirements

  1. OVN central (northd + NB/SB DBs) + local OVS integration bridge `br-int`.
  2. Logical switch `ls1`, ports + addresses; logical router `lr1` connecting `ls1` & `ls2`.
  3. Two VM/namespace "ports" bound to OVN, cross-switch routing via `lr1`.



### ✅ Success Criteria

  * `ovn-nbctl show` mein logical topology.
  * `ovn-sbctl show` mein chassis/port-bindings.
  * Cross-logical-switch ping via logical router.



### 💡 Hints

**Hint 1 — Soch**

  * OVN do DBs: **Northbound (NB)** = desired logical topology (switches/routers/ports), **Southbound (SB)** = computed physical flows + bindings. `ovn-northd` NB→SB translate karta hai; `ovn-controller` har host par OVS `br-int` mein flows install karta hai.
  * Aap logical objects banate ho (`ovn-nbctl`), OVN unhe OVS flows mein turn karta hai — aapko manual OpenFlow nahi likhni.

**Hint 2 — Toolbox**

  * Integration bridge: `ovs-vsctl add-br br-int`.
  * Chassis config: `ovs-vsctl set open . external-ids:system-id=<id> external-ids:ovn-remote=unix:/var/run/ovn/ovnsb_db.sock external-ids:ovn-encap-type=geneve external-ids:ovn-encap-ip=127.0.0.1`.
  * NB: `ovn-nbctl ls-add ls1`; `ovn-nbctl lsp-add ls1 p1`; `ovn-nbctl lsp-set-addresses p1 "00:00:00:00:00:01 10.1.1.5"`.
  * Router: `ovn-nbctl lr-add lr1`; connect via router ports + `lsp-set-type ... router` \+ `lsp-set-options router-port=...`.
  * Bind a VIF: `ovs-vsctl add-port br-int vif1 -- set interface vif1 external-ids:iface-id=p1`.
  * Inspect: `ovn-nbctl show`, `ovn-sbctl show`, `ovs-ofctl dump-flows br-int`.

**Hint 3 — Skeleton**
    
    
    ovs-vsctl add-br br-int
    # chassis external-ids (system-id, ovn-remote, encap geneve, encap-ip)
    ovn-nbctl ls-add ls1 ; ovn-nbctl ls-add ls2
    ovn-nbctl lsp-add ls1 ls1-p1 ; ovn-nbctl lsp-set-addresses ls1-p1 "00:..:01 10.1.1.5"
    ovn-nbctl lr-add lr1
    # add router ports to lr1 for 10.1.1.1/24 and 10.1.2.1/24, link ls1/ls2 to lr1
    # bind VIFs into br-int with external-ids:iface-id matching lsp names
    ovn-nbctl show ; ovn-sbctl show
    

Full walkthrough → Appendix G. (OVN do-node setup ke liye references dekho.)

* * *

## 8\. Scenario H — Chaos! Troubleshooting

### 🎯 The Scenario

Instructor ek fault inject karega; candidate diagnose + fix kare. Faults: port wrong VLAN tag; OpenFlow drop rule chhupa hua; bond member down / LACP not negotiating; ingress policing leftover (slow); NetFlow target galat; OVN port-binding missing.

### 💡 Hints

**Hint 1 — Methodology**

  * OVS truth: `ovs-vsctl show` (ports/tags/bonds), `ovs-ofctl dump-flows br0` (kaunse flows? counters?), `ovs-appctl fdb/show` (learning), `ovs-appctl bond/show`+`lacp/show`, `ovs-vsctl list interface <p>` (policing/errors).
  * "Ping fail par link up" → VLAN tag mismatch ya OpenFlow drop. "Slow" → ingress_policing/QoS. "Bond ek hi link" → LACP not negotiated.
  * tcpdump on the specific port = ground truth.

**Hint 2 — Decision table**

Symptom| Check  
---|---  
same-subnet ping fail| `ovs-vsctl show` tags; `ovs-ofctl dump-flows` for drop  
traffic slow| `ovs-vsctl list interface <p>` ingress_policing_rate; QoS queues  
bond not load-balancing| `ovs-appctl lacp/show` (negotiated?), members up?  
no flow export| `ovs-vsctl list netflow` target; tcpdump udp 2055  
OVN no connectivity| `ovn-sbctl show` port-binding; iface-id match? br-int flows  
  
Fixes → Appendix H.

* * *

## 9\. Appendix: Solution Sketches (spoilers!)

**Appendix A — bridge + ports**
    
    
    ovs-vsctl add-br br0
    add_host h1 10.0.0.1/24 br0 ; add_host h2 10.0.0.2/24 br0
    ip netns exec h1 ping -c3 10.0.0.2
    ovs-vsctl show ; ovs-appctl fdb/show br0
    

**Appendix B — VLANs**
    
    
    ovs-vsctl set port h1-ovs tag=10 ; ovs-vsctl set port h2-ovs tag=10
    ovs-vsctl set port h3-ovs tag=20 ; ovs-vsctl set port h4-ovs tag=20
    ip netns exec h1 ping -c2 10.0.0.2   # OK ; ping 10.0.0.3 -> FAIL
    # trunk: ovs-vsctl add-port br0 trunk0 ; ovs-vsctl set port trunk0 trunks=10,20
    tcpdump -e -ni trunk0 vlan
    

**Appendix C — bond + LACP**
    
    
    ovs-vsctl add-br br0 ; ovs-vsctl add-br br1
    ip link add l1a type veth peer name l1b ; ip link add l2a type veth peer name l2b
    for i in l1a l1b l2a l2b; do ip link set $i up; done
    ovs-vsctl add-bond br0 bondA l1a l2a lacp=active bond_mode=balance-tcp
    ovs-vsctl add-bond br1 bondB l1b l2b lacp=active bond_mode=balance-tcp
    sleep 5 ; ovs-appctl lacp/show bondA ; ovs-appctl bond/show bondA
    # failover: ip link set l1a down -> traffic on l2a
    

**Appendix D — OpenFlow**
    
    
    ovs-vsctl set bridge br0 protocols=OpenFlow13
    ovs-ofctl -O OpenFlow13 show br0
    ovs-ofctl -O OpenFlow13 del-flows br0
    ovs-ofctl -O OpenFlow13 add-flow br0 "priority=100,in_port=1,actions=output:2"
    ovs-ofctl -O OpenFlow13 add-flow br0 "priority=100,in_port=2,actions=output:1"
    ovs-ofctl -O OpenFlow13 add-flow br0 "priority=200,icmp,in_port=1,actions=drop"
    ovs-ofctl -O OpenFlow13 dump-flows br0
    # restore learning: ovs-ofctl -O OpenFlow13 add-flow br0 "priority=0,actions=NORMAL"
    

**Appendix E — NetFlow/sFlow**
    
    
    # NetFlow
    ovs-vsctl -- set Bridge br0 netflow=@nf -- --id=@nf create NetFlow targets=\"127.0.0.1:2055\" active-timeout=30
    tcpdump -ni lo udp port 2055 &
    ip netns exec h1 ping -c20 10.0.0.2
    # sFlow
    ovs-vsctl -- --id=@s create sFlow agent=lo target=\"127.0.0.1:6343\" sampling=64 polling=10 -- set bridge br0 sflow=@s
    # cleanup: ovs-vsctl clear Bridge br0 netflow ; ovs-vsctl clear bridge br0 sflow
    

**Appendix F — Bandwidth (policing + QoS)**
    
    
    ovs-vsctl set interface h1-ovs ingress_policing_rate=5000 ingress_policing_burst=500
    ip netns exec h1 iperf3 -c 10.0.0.2   # ~5 mbit ; reset rate=0
    ovs-vsctl set port h2-ovs qos=@q -- --id=@q create qos type=linux-htb \
      other-config:max-rate=100000000 queues:0=@q0 queues:1=@q1 \
      -- --id=@q0 create queue other-config:max-rate=5000000 \
      -- --id=@q1 create queue other-config:max-rate=50000000
    ovs-ofctl -O OpenFlow13 add-flow br0 "ip,nw_dst=10.0.0.2,actions=set_queue:0,NORMAL"
    ovs-vsctl list queue
    # cleanup: ovs-vsctl clear port h2-ovs qos ; ovs-vsctl -- --all destroy qos -- --all destroy queue
    

**Appendix G — OVN (single node)**
    
    
    systemctl enable --now ovn-central ovn-host        # (Ubuntu) ovn-northd, NB/SB ovsdb
    ovs-vsctl add-br br-int
    ovs-vsctl set open . external-ids:system-id=$(uuidgen) \
      external-ids:ovn-remote=unix:/var/run/ovn/ovnsb_db.sock \
      external-ids:ovn-encap-type=geneve external-ids:ovn-encap-ip=127.0.0.1
    # logical switches
    ovn-nbctl ls-add ls1 ; ovn-nbctl ls-add ls2
    ovn-nbctl lsp-add ls1 ls1-p1 ; ovn-nbctl lsp-set-addresses ls1-p1 "00:00:00:00:01:01 10.1.1.5"
    ovn-nbctl lsp-add ls2 ls2-p1 ; ovn-nbctl lsp-set-addresses ls2-p1 "00:00:00:00:02:01 10.1.2.5"
    # logical router joining both
    ovn-nbctl lr-add lr1
    ovn-nbctl lrp-add lr1 lr1-ls1 00:00:00:00:ff:01 10.1.1.1/24
    ovn-nbctl lrp-add lr1 lr1-ls2 00:00:00:00:ff:02 10.1.2.1/24
    ovn-nbctl lsp-add ls1 ls1-lr ; ovn-nbctl lsp-set-type ls1-lr router
    ovn-nbctl lsp-set-addresses ls1-lr router ; ovn-nbctl lsp-set-options ls1-lr router-port=lr1-ls1
    ovn-nbctl lsp-add ls2 ls2-lr ; ovn-nbctl lsp-set-type ls2-lr router
    ovn-nbctl lsp-set-addresses ls2-lr router ; ovn-nbctl lsp-set-options ls2-lr router-port=lr1-ls2
    # bind VIFs (namespaces) into br-int with external-ids:iface-id = ls1-p1 / ls2-p1
    ovn-nbctl show ; ovn-sbctl show
    

> Note: VIF binding + namespace plumbing detail OVN tutorials mein (references). Do-node setup zyada realistic hai.

**Appendix H — Chaos fixes**

Fault| Symptom| Fix  
---|---|---  
wrong VLAN tag| same-subnet ping fail| `ovs-vsctl set port <p> tag=<correct>`  
hidden OpenFlow drop| ping fail, dump-flows shows drop| `ovs-ofctl del-flows` the drop; restore NORMAL  
bond member down| bond uses one link| `ip link set <member> up`  
LACP not negotiating| `lacp/show` not "negotiated"| `lacp=active` both ends, members up  
ingress policing leftover| slow| `ovs-vsctl set interface <p> ingress_policing_rate=0`  
netflow wrong target| no exports at collector| fix `targets` in NetFlow record  
OVN iface-id mismatch| no connectivity| set `external-ids:iface-id` = lsp name  
  
* * *

## 10\. Appendix Z: Instructor Fault Scripts
    
    
    #!/usr/bin/env bash
    # inject-fault.sh (OVS) — picks one. Don't reveal.
    F=$(( (RANDOM % 6) + 1 ))
    case $F in
     1) sudo ovs-vsctl set port h2-ovs tag=99 ;;                                   # VLAN tag wrong
     2) sudo ovs-ofctl -O OpenFlow13 add-flow br0 "priority=999,icmp,actions=drop" ;; # hidden drop
     3) sudo ip link set l1a down ;;                                               # bond member down
     4) sudo ovs-vsctl set interface h1-ovs ingress_policing_rate=512 ;;           # throttle
     5) sudo ovs-vsctl set Bridge br0 netflow=@nf -- --id=@nf create NetFlow targets=\"127.0.0.1:9999\" 2>/dev/null ;; # bad collector
     6) sudo ovs-ofctl -O OpenFlow13 del-flows br0 ;;                              # wipe flows (no forwarding if learning replaced)
    esac
    echo "Fault injected (#$F). Candidate: diagnose & fix."
    

Reset: `ovs-vsctl del-br br0; ovs-vsctl del-br br1; ovs-vsctl del-br br-int` \+ rebuild; clear policing/qos.

* * *

## 11\. Reference Links

  * Open vSwitch docs — https://docs.openvswitch.org/
  * `ovs-vsctl` man — https://www.openvswitch.org/support/dist-docs/ovs-vsctl.8.html
  * `ovs-ofctl` man — https://www.openvswitch.org/support/dist-docs/ovs-ofctl.8.html
  * OVS QoS HOWTO — https://docs.openvswitch.org/en/latest/howto/qos/
  * OVS bonding & LACP — https://docs.openvswitch.org/en/latest/topics/bonding/
  * OpenFlow spec (ONF) — https://opennetworking.org/software-defined-standards/specifications/
  * OVS NetFlow/sFlow/IPFIX — https://docs.openvswitch.org/en/latest/topics/sflow/
  * OVN architecture — https://docs.ovn.org/en/latest/
  * `ovn-nbctl` man — https://www.ovn.org/support/dist-docs/ovn-nbctl.8.html
  * nfdump (NetFlow collector) — https://github.com/phaag/nfdump



* * *

_OVS = programmable switch (config DB + OpenFlow). Truth`ovs-vsctl show` \+ `ovs-ofctl dump-flows` mein milti hai. LACP partner ke bina nahi — do OVS bridges back-to-back se lab mein negotiate karo. tcpdump har port par chalega. 🧠🛠️_
