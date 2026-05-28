# Final Hands-On Test — Linux Networking (4 Hours) — Setup · Troubleshooting · MCQs (Hinglish)

> Yeh **capstone certification exam** poori series (Labs 1–8) ko cover karta hai. Total **4 ghante (240 min)** , **100 marks**. Teen parts: **(I) Setup/Build** , **(II) Troubleshooting (injected faults)** , **(III) MCQs**. Candidate-facing instructions + invigilator/instructor pack (fault scripts + answer keys) dono yahin hain.
> 
> Style series ke saath consistent — namespaces/VMs par stock kernel. Candidate apna kaam **evidence (commands + output/screenshots)** ke saath submit kare.

* * *

## Table of Contents

  0. Exam Rules, Environment & Scoring
  1. Part I — Setup / Build (90 min, 40 marks)
  2. Part II — Troubleshooting (90 min, 35 marks)
  3. Part III — MCQs (45 min, 25 marks)
  4. Candidate Answer Sheet (template)
  5. INSTRUCTOR PACK — Fault Scripts, Rubric & Answer Keys



* * *

## 0\. Exam Rules, Environment & Scoring

### Time & marks

Part| Topic| Time| Marks  
---|---|---|---  
I| Setup / Build| 90 min| 40  
II| Troubleshooting (faults)| 90 min| 35  
III| MCQs| 45 min| 25  
—| Buffer / submission| 15 min| —  
**Total**| | **240 min**| **100**  
  
**Pass:** ≥ 60/100, with **≥ 50%** in _each_ of Part I and Part II (purely MCQ se pass nahi).

### Environment (provide to candidate)

  * 1 Linux host (Ubuntu 22.04/24.04 ya Rocky 9), sudo/root.
  * Pre-installed: `iproute2, openvswitch-switch, frr, nftables, iptables, conntrack, strongswan, openvpn, easy-rsa, dnsmasq, openssl, nginx, iperf3, tcpdump, wireguard-tools, bind-utils/dnsutils`.
  * Internet optional (ACME/DNS upstream ke liye self-hosted/local alternatives diye).
  * Candidate namespaces use kar sakta hai (single host) ya VMs/containers.



### Rules

  * Man pages / `--help` / official docs allowed. Internet search **not** allowed (unless invigilator permits for package docs).
  * Har task ka **evidence** do: command + relevant output (text or screenshot) answer sheet mein.
  * Troubleshooting mein: **root cause + fix + verification** teeno chahiye (sirf fix se partial marks).



### Allowed reference (one page)

  * Port/proto cheat: SSH 22, DNS 53, DHCP 67/68, HTTP 80, HTTPS 443, SMTP 25, OpenVPN 1194, IKE 500/4500, ESP proto 50, WireGuard (lab) 51820, BGP 179, NetFlow 2055, sFlow 6343, VXLAN 4789, OpenFlow 6653.



* * *

## 1\. Part I — Setup / Build (90 min, 40 marks)

> Goal: ek chhota "office + datacenter" environment build karo. Har task self-contained; jitne ho sakein utne complete karo. Evidence attach karo.

### Task 1 — Routed core (8 marks)

Teen namespaces `r1, r2, r3` se ek routed core banao (do /30 links). **OSPF area 0** (FRR) se `r1` ki LAN `192.168.1.0/24` aur `r3` ki LAN `192.168.3.0/24` ek dusre ko dynamically seekhें. **Evidence:** `show ip ospf neighbor` (FULL), `show ip route ospf`, LAN-to-LAN ping.

### Task 2 — Edge NAT + firewall (8 marks)

`r1` ko edge banao: LAN `192.168.1.0/24` ke liye **SNAT/MASQUERADE** uplink par, ek **DNAT** port-forward (uplink:8080 → internal `192.168.1.20:80`), aur **nftables stateful firewall** (default-drop input, established/related + SSH + ICMP allow). **Evidence:** `nft list ruleset`, `iptables -t nat -S` (or nft nat), `conntrack -L` showing a NAT entry.

### Task 3 — Overlay (8 marks)

`r1` aur `r3` ke beech ek **VXLAN (VNI 10)** overlay banao (underlay = core), do tenant endpoints same `10.0.10.0/24` mein, cross-site ping over overlay. **Evidence:** `ip -d link show vxlan10`, `bridge fdb show dev vxlan10`, overlay ping, `tcpdump udp 4789`.

### Task 4 — Services: DHCP + DNS + HTTPS (10 marks)

Ek LAN segment par: **dnsmasq** se DHCP (range + gateway + DNS) aur **local DNS** (`web.lab.local → <ip>`). Us IP par ek **HTTPS server** (nginx) chalao apni **CA-signed cert (SAN sahit)** ke saath; ek client TLS verify kare. **Evidence:** client DHCP lease, `dig web.lab.local`, `curl --cacert ca.crt https://web.lab.local` success.

### Task 5 — VPN OR OVS QoS (choose one) (6 marks)

**Option A (VPN):** `r1`↔`r3` ke beech **IPSec site-to-site** (strongSwan, IKEv2, PSK) **ya** ek **OpenVPN** server+client (TLS). LAN-to-LAN encrypted ping. **Option B (OVS QoS):** Ek **OVS bridge** par do hosts; ek port ko **5 mbit** policing/QoS se cap karo, doosre ko free; iperf3 se prove. **Evidence (A):** `swanctl --list-sas` / OpenVPN "Initialization Sequence Completed" + `tcpdump esp`/`udp 1194`. **(B):** `iperf3` before/after + `ovs-vsctl list qos/queue`.

> **Part I rubric:** har task: build correct (60%) + verification evidence (40%). Partial credit for partial builds.

* * *

## 2\. Part II — Troubleshooting (90 min, 35 marks)

> Invigilator candidate ke working environment mein (Part I ke baad, ya ek pre-built "golden" environment par) **5 faults** inject karega (Section 5 ka injector). Candidate ko **5 incidents** diye jaate hain. Har incident: **(a) symptom likho, (b) root cause, (c) fix command(s), (d) verification**. (7 marks each.)

### Incident format (candidate fills per incident)
    
    
    Incident #: ___
    Reported symptom (observed): ______________________________
    Diagnosis steps taken (commands): _________________________
    Root cause: _______________________________________________
    Fix applied (commands): ___________________________________
    Verification (command + result): __________________________
    

### Fault pool (candidate ko categories pata hain, exact fault nahi)

Faults in conle aayenge (Labs 1–8 ke topics):

  * **Routing:** OSPF MTU/area mismatch, passive-interface; BGP wrong AS / blocked 179.
  * **L2/Interfaces:** wrong VLAN tag (Linux/OVS), bond member down, STP blocking, hidden OpenFlow drop.
  * **NAT/Firewall:** missing MASQUERADE, FORWARD drop, missing established rule, conntrack table tiny.
  * **Bandwidth:** leftover `tc tbf`/ingress policing throttle, netem loss/delay.
  * **Tunnels/VPN:** GRE wrong remote / MTU, VXLAN VNI mismatch / FDB gone, WireGuard allowed-ips/port, IPSec PSK/proposal/TS mismatch, OpenVPN cipher/tls-crypt/cert.
  * **DNS/DHCP:** dnsmasq down/iface, missing dhcp-range, blocked 67/68, DNS upstream missing, resolv.conf wrong.
  * **TLS/PKI:** SAN mismatch, expired cert, missing intermediate, key/cert mismatch, clock skew.



### Scoring per incident (7 marks)

  * Correct **root cause** : 3
  * Correct **fix** : 2
  * Correct **verification evidence** : 2
  * (No-change "lucky" fixes without diagnosis: max 3.)



* * *

## 3\. Part III — MCQs (45 min, 25 marks)

> 25 questions × 1 mark. Single best answer unless stated. (Answer key Section 5 mein — candidate copy se hata dena.)

**Q1.** Bridge OSI model ke kis layer par operate karta hai? A) L1 B) L2 C) L3 D) L4

**Q2.** Broadcast MAC address kya hai? A) 00:00:00:00:00:00 B) FF:FF:FF:FF:FF:FF C) 01:00:5E:00:00:01 D) AA:BB:CC:DD:EE:FF

**Q3.** `/26` subnet mein usable hosts kitne? A) 30 B) 62 C) 64 D) 126

**Q4.** Ping kis protocol par chalता hai? A) TCP B) UDP C) ICMP D) ARP

**Q5.** Linux par IP forwarding enable karne ka sysctl? A) net.ipv4.ip_forward B) net.ipv4.conf.all.forwarding only C) net.core.forward D) kernel.forward

**Q6.** SNAT/MASQUERADE kis chain par lagti hai (iptables nat)? A) PREROUTING B) POSTROUTING C) INPUT D) FORWARD

**Q7.** DNAT (port-forward) kis chain par? A) PREROUTING B) POSTROUTING C) OUTPUT D) INPUT

**Q8.** HAProxy/Nginx load balancer me "same client → same backend" ke liye Nginx directive? A) least_conn B) round-robin C) ip_hash D) weight

**Q9.** STP ka primary purpose? A) speed up DNS B) prevent L2 loops C) encrypt frames D) assign IPs

**Q10.** 802.1Q kis cheez ke liye hai? A) link aggregation B) VLAN tagging C) spanning tree D) NAT

**Q11.** Bonding mode jo LACP use karta hai? A) balance-rr (0) B) active-backup (1) C) 802.3ad (4) D) balance-tlb (5)

**Q12.** Kaunsa bond mode **switch-independent** aggregation deta hai (no LACP/switch config)? A) 802.3ad B) balance-tlb/alb C) active-backup only D) none

**Q13.** TAP vs TUN — TUN kis layer par operate karta hai? A) L2 (frames) B) L3 (IP packets) C) L4 D) L7

**Q14.** tcpdump **capture filter** kis syntax mein hota hai? A) Wireshark display filter B) BPF C) regex D) SQL

**Q15.** Wireshark **display filter** for ICMP echo request? A) icmp.type==0 B) icmp.type==8 C) icmp.request D) ip.icmp

**Q16.** `tc` kis traffic direction ko natively shape karta hai? A) ingress only B) egress C) both equally without ifb D) none

**Q17.** Per-port differential bandwidth ke liye kaunsa qdisc? A) tbf B) netem C) htb (classful) D) pfifo

**Q18.** GRE outer packet kis IP protocol number ka use karta hai? A) 6 B) 17 C) 47 D) 50

**Q19.** VXLAN ka default UDP port? A) 4789 B) 1194 C) 500 D) 6081

**Q20.** WireGuard mein `allowed-ips` ka dual role? A) only routing B) only firewall C) routing + crypto-key-routing D) DNS

**Q21.** IPSec ka data-plane protocol (encryption) kaunsa, aur IP proto number? A) AH, 51 B) ESP, 50 C) IKE, 500 D) GRE, 47

**Q22.** IPSec IKE/NAT-T ke UDP ports? A) 500 / 4500 B) 53 / 67 C) 1194 / 443 D) 179 / 646

**Q23.** OpenVPN default port/proto? A) TCP 443 B) UDP 1194 C) UDP 500 D) TCP 22

**Q24.** OSPF neighbor "stuck in ExStart/Exchange" ka classic cause? A) wrong password only B) MTU mismatch C) different OS D) firewall on loopback

**Q25.** BGP session state jab peer reachable nahi? A) Established B) Idle/Active/Connect C) OpenConfirm D) Full

**Q26.** eBGP peers ki default TTL behaviour? A) directly-connected (TTL 1), else ebgp-multihop B) TTL 255 always C) no TTL D) uses OSPF

**Q27.** nftables stateful firewall ki pehli important rule usually? A) drop all B) ct state established,related accept C) accept all D) log only

**Q28.** conntrack table full hone par kya hota hai? A) faster routing B) new connections dropped C) NAT disabled permanently D) DNS fails only

**Q29.** Modern TLS certs me hostname kahaan match hona chahiye? A) CN only B) SAN (Subject Alternative Name) C) issuer field D) serial

**Q30.** "unable to get local issuer certificate" ka common cause? A) expired key B) missing intermediate / untrusted root C) wrong cipher D) clock fast

**Q31.** mTLS ka matlab? A) server-only auth B) client + server dono cert se auth C) no encryption D) multi-CDN TLS

**Q32.** ACME protocol kis kaam aata hai? A) routing B) automated certificate issuance/renewal C) packet capture D) NAT

**Q33.** OVS me explicit forwarding rules kis tool se? A) ovs-vsctl B) ovs-ofctl (OpenFlow) C) ovs-appctl D) nft

**Q34.** OVS port ko access VLAN 10 banane ka command? A) ovs-vsctl set port p tag=10 B) ovs-vsctl set port p trunks=10 C) ip link vlan D) nft vlan 10

**Q35.** NetFlow/sFlow kis kaam aate hain? A) encryption B) flow/traffic telemetry export C) DHCP D) DNS

**Q36.** OVN Northbound DB kya store karta hai? A) physical flows B) desired logical topology C) conntrack D) certs

**Q37.** dnsmasq ek hi process me kya-kya de sakta hai? A) only DNS B) only DHCP C) DHCP + DNS (+ TFTP) D) routing

**Q38.** DHCP DORA ka sahi order? A) Discover-Offer-Request-Ack B) Offer-Discover-Ack-Request C) Request-Ack-Discover-Offer D) Discover-Request-Offer-Ack

**Q39.** Tunnel par "small ping OK, large transfer stalls" — sabse likely cause? A) wrong DNS B) MTU/encapsulation overhead C) expired cert D) BGP down

**Q40.** Squid proxy ka default port aur ek "cache hit" log token? A) 3128, TCP_HIT B) 8080, MISS C) 53, HIT D) 1194, CACHE

> (Exam 25 questions ka hai — invigilator in 40 me se **25 chunega** ya sabhi de sakta hai 40-mark variant ke liye. Default: Q1–Q25 use karo for 25 marks.)

* * *

## 4\. Candidate Answer Sheet (template)
    
    
    NAME: ______________________  DATE: __________  ENV: (namespaces / VMs)
    
    === PART I (Setup) — attach evidence per task ===
    Task1 OSPF:        [ ] done   evidence ref: ____
    Task2 NAT+FW:      [ ] done   evidence ref: ____
    Task3 VXLAN:       [ ] done   evidence ref: ____
    Task4 DHCP/DNS/TLS:[ ] done   evidence ref: ____
    Task5 (A/B):       [ ] done   evidence ref: ____
    
    === PART II (Troubleshooting) — 5 incidents ===
    (Per incident: symptom / diagnosis cmds / root cause / fix / verification)
    Incident 1: ...
    Incident 2: ...
    Incident 3: ...
    Incident 4: ...
    Incident 5: ...
    
    === PART III (MCQ) ===
    1__ 2__ 3__ 4__ 5__ 6__ 7__ 8__ 9__ 10__
    11__12__13__14__15__16__17__18__19__20__
    21__22__23__24__25__
    

* * *

## 5\. INSTRUCTOR PACK — Fault Scripts, Rubric & Answer Keys

> ⚠️ Yeh section candidate copy se **hata do**.

### 5.1 — Part II fault injector (pick 5 distinct)
    
    
    #!/usr/bin/env bash
    # exam-faults.sh — inject N distinct faults. Adjust device/ns/paths to the exam env.
    inject(){ case $1 in
     1) sudo ip netns exec r1 ip route del default 2>/dev/null ;;                                  # routing: default gw gone
     2) vtysh -c 'conf t' -c 'interface eth0' -c 'ip ospf mtu 9000' ;;                              # OSPF MTU mismatch
     3) sudo nft add rule inet filter forward drop ;;                                               # FW: forward drop
     4) sudo iptables -t nat -F POSTROUTING ;;                                                      # NAT gone
     5) sudo tc qdisc add dev r1-h2 root tbf rate 1mbit burst 16kbit latency 400ms 2>/dev/null ;;   # bandwidth throttle
     6) sudo ip netns exec r3 ip link set vxlan10 type vxlan id 20 2>/dev/null ;;                   # VXLAN VNI mismatch
     7) sudo pkill -f 'dnsmasq.*lab' ;;                                                             # DHCP/DNS down
     8) sudo sed -i 's/SuperSecretLabKey123/WRONG/' /etc/swanctl/swanctl.conf; sudo swanctl --load-all 2>/dev/null ;; # IPSec PSK
     9) cp server.crt fullchain.crt 2>/dev/null ;;                                                  # TLS missing intermediate
     10) sudo conntrack -F; sudo sysctl -w net.netfilter.nf_conntrack_max=64 ;;                     # conntrack tiny
     11) sudo ovs-ofctl -O OpenFlow13 add-flow br0 "priority=999,icmp,actions=drop" 2>/dev/null ;;  # OVS hidden drop
     12) sudo date -s "2031-01-01" ;;                                                               # TLS clock skew
    esac; echo "injected $1"; }
    # choose 5 distinct, e.g.:
    for f in 2 3 5 6 9; do inject $f; done
    

### 5.2 — Reset
    
    
    #!/usr/bin/env bash
    # restore from backups; flush fault state
    sudo nft flush ruleset 2>/dev/null
    sudo iptables -F; sudo iptables -t nat -F
    sudo tc qdisc del dev r1-h2 root 2>/dev/null
    sudo sysctl -w net.netfilter.nf_conntrack_max=262144
    sudo cp /etc/swanctl/swanctl.conf.good /etc/swanctl/swanctl.conf 2>/dev/null; sudo swanctl --load-all 2>/dev/null
    sudo cp server.crt.good server.crt 2>/dev/null; cp fullchain.good fullchain.crt 2>/dev/null
    sudo timedatectl set-ntp true 2>/dev/null || sudo ntpdate pool.ntp.org 2>/dev/null
    echo "reset done — rebuild tunnels/services as needed"
    

### 5.3 — Part I rubric (40)

Task| Build| Verify| Total  
---|---|---|---  
1 OSPF| 5| 3| 8  
2 NAT+FW| 5| 3| 8  
3 VXLAN| 5| 3| 8  
4 DHCP/DNS/TLS| 6| 4| 10  
5 VPN/OVS| 4| 2| 6  
  
### 5.4 — Part II rubric (35) — per incident /7

Root cause 3 + Fix 2 + Verification 2. 5 incidents × 7 = 35.

### 5.5 — MCQ answer key
    
    
    1 B    2 B    3 B    4 C    5 A
    6 B    7 A    8 C    9 B    10 B
    11 C   12 B   13 B   14 B   15 B
    16 B   17 C   18 C   19 A   20 C
    21 B   22 A   23 B   24 B   25 B
    26 A   27 B   28 B   29 B   30 B
    31 B   32 B   33 B   34 A   35 B
    36 B   37 C   38 A   39 B   40 A
    

### 5.6 — Grade boundaries

Total| Grade  
---|---  
90–100| Distinction  
75–89| Merit  
60–74| Pass  
< 60| Fail (retake)  
  
(Plus the per-part minimum: ≥50% in Part I and Part II required to pass.)

* * *

_Exam philosophy:**build it, break it, fix it, explain it.** Setup proves you can stand things up; troubleshooting proves you can think under pressure (symptom → layer → tool → one change → verify); MCQs check breadth. 4 ghante, full series. All the best! 🧠🛠️🔐_
