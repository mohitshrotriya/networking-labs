# Bandwidth, Traffic Shaping & Chaos Troubleshooting Lab — Scenario & Hints Edition (Hinglish)

> Series ka agla lab: **bandwidth measure karna (iperf3), bandwidth ghatana/badhana (`tc`: tbf/htb/netem), per-port differential shaping, aur ek "chaos" troubleshooting challenge** jisme instructor ek fault inject karega aur candidate ko diagnose + fix karna hai.
> 
> Format wahi: 🎯 scenario → 📋 requirements → ✅ success criteria → 💡 progressive hints (collapsible). End mein **Appendix: Solution Sketches** \+ **instructor fault-injection scripts**. Pehle khud try karo, atko to hint kholo.

* * *

## Table of Contents

  0. Setup, Topology & Tools
  1. Scenario A — Baseline bandwidth (hosts & multiple ports)
  2. Scenario B — Reduce bandwidth between src & dst hosts, retest
  3. Scenario C — Per-port differential shaping (one slow, one fast)
  4. Scenario D — Chaos! Fault injection & troubleshooting
  5. Appendix: Solution Sketches (spoilers!)
  6. Appendix Z: Instructor Fault-Injection & Reset Scripts
  7. Reference Links



* * *

## 0\. Setup, Topology & Tools

### Topology (router beech mein = clean choke point)

Hum ek 3-namespace topology banayenge: **h1 → router → h2** (do subnets). Router beech mein hai, isliye shaping aur chaos dono uspar lagana saaf rehta hai.
    
    
      [ h1 ]                         [ router r ]                       [ h2 ]
      10.0.1.10/24  --veth(L1)--  10.0.1.1/24 | 10.0.2.1/24  --veth(L2)--  10.0.2.10/24
      gw 10.0.1.1                  ip_forward=1                            gw 10.0.2.1
    

  * **iperf3 servers** h2 par 2 ports par chalengе: **5201** aur **5202**.
  * **iperf3 client** h1 par.
  * Shaping/chaos mostly **router** par (interface `r-h2`, jo h2 ki taraf egress hai) — yahi h1→h2 throughput control karta hai.



### One-shot setup script (topology khada karo)
    
    
    #!/usr/bin/env bash
    set -e
    # namespaces
    for ns in h1 r h2; do sudo ip netns add $ns 2>/dev/null || true; done
    # veth: h1<->r  (L1)  and  r<->h2 (L2)
    sudo ip link add h1-r  type veth peer name r-h1
    sudo ip link add r-h2  type veth peer name h2-r
    # place ends
    sudo ip link set h1-r netns h1 ; sudo ip link set r-h1 netns r
    sudo ip link set r-h2 netns r  ; sudo ip link set h2-r netns h2
    # h1
    sudo ip netns exec h1 sh -c 'ip addr add 10.0.1.10/24 dev h1-r; ip link set h1-r up; ip link set lo up; ip route add default via 10.0.1.1'
    # router
    sudo ip netns exec r  sh -c 'ip addr add 10.0.1.1/24 dev r-h1; ip addr add 10.0.2.1/24 dev r-h2; ip link set r-h1 up; ip link set r-h2 up; ip link set lo up; sysctl -w net.ipv4.ip_forward=1'
    # h2
    sudo ip netns exec h2 sh -c 'ip addr add 10.0.2.10/24 dev h2-r; ip link set h2-r up; ip link set lo up; ip route add default via 10.0.2.1'
    echo "Topology ready. Test: sudo ip netns exec h1 ping -c2 10.0.2.10"
    

> Isे `lab-setup.sh` mein save karke `bash lab-setup.sh` chala lo. (Reset/teardown Appendix Z mein.)

### Tools
    
    
    # Ubuntu
    sudo apt install -y iperf3 iproute2 tcpdump
    # Rocky
    sudo dnf install -y iperf3 iproute-tc tcpdump
    

Tool| Kaam  
---|---  
`iperf3`| bandwidth/throughput measure (TCP & UDP), per-port  
`tc` (qdisc/class/filter)| traffic shaping — rate limit, latency, loss, per-port  
`tbf`| Token Bucket Filter — simple flat rate cap  
`htb`| Hierarchical Token Bucket — classful, **per-port** rates  
`netem`| network emulator — delay, jitter, loss, reorder, dup  
`ping`/`traceroute`/`ss`/`tcpdump`| troubleshooting  
  
### Direction samajh lo (zaroori!)

`tc` **egress** (outgoing) traffic ko shape karta hai jis interface par lagao. h1→h2 ka data router se **`r-h2`** se nikalta hai → isliye h1→h2 throughput ke liye **`r-h2` par shape** karo. iperf3 default mein client→server (h1→h2) bhejta hai; `-R` lagao to ulta (h2→h1) test hota hai (woh `r-h1` se nikalta hai).

* * *

## 1\. Scenario A — Baseline bandwidth (hosts & multiple ports)

### 🎯 The Scenario

Kuch shape karne se pehle **baseline** chahiye. h2 par do iperf3 servers (port **5201** aur **5202**) chalao, h1 se dono ko measure karo — TCP aur UDP dono. Yeh numbers aage ke comparisons ka reference banenge.

### 📋 Requirements

  1. h2 par iperf3 server **5201** aur **5202** dono par (daemon/background).
  2. h1 se TCP throughput measure (port 5201 aur 5202 alag-alag).
  3. Ek UDP test bhi (target bitrate de kar) aur ek reverse (`-R`) test.
  4. Numbers note karo (Mbps).



### ✅ Success Criteria

  * `iperf3 -c 10.0.2.10 -p 5201` → ek TCP throughput number.
  * Port 5202 par bhi similar number (abhi koi shaping nahi, to dono ~same).
  * UDP test loss% aur jitter dikhaye; `-R` reverse direction measure kare.



### 💡 Hints

**Hint 1 — Soch**

  * iperf3 ek **server** (listener) aur ek **client** (generator) maangta hai. Server `-s`, client `-c <server-ip>`. Port `-p`.
  * Ek hi machine par do ports par do servers chala sakte ho — alag `-p`.
  * TCP test "kitni bandwidth mil rahi"; UDP test mein aap target rate dete ho (`-b`) aur loss/jitter dekhte ho.

**Hint 2 — Toolbox**

  * Server (h2): `iperf3 -s -p 5201` (background ke liye `-D` ya `&`), doosra `-p 5202`.
  * Client (h1) TCP: `iperf3 -c 10.0.2.10 -p 5201` ; duration `-t 10` ; parallel streams `-P 4`.
  * UDP: `iperf3 -c 10.0.2.10 -p 5201 -u -b 100M`.
  * Reverse (download): add `-R`.
  * Namespaces mein: har command ke aage `sudo ip netns exec <ns> ...`.

**Hint 3 — Skeleton**
    
    
    # h2 (servers)
    ip netns exec h2 iperf3 -s -p 5201 -D
    ip netns exec h2 iperf3 -s -p 5202 -D
    
    # h1 (client)
    ip netns exec h1 iperf3 -c 10.0.2.10 -p 5201 -t 10           # TCP baseline 5201
    ip netns exec h1 iperf3 -c 10.0.2.10 -p 5202 -t 10           # TCP baseline 5202
    ip netns exec h1 iperf3 -c 10.0.2.10 -p 5201 -u -b 200M -t 10  # UDP + loss/jitter
    ip netns exec h1 iperf3 -c 10.0.2.10 -p 5201 -R -t 10          # reverse
    

Details → Appendix A.

* * *

## 2\. Scenario B — Reduce bandwidth between src & dst hosts, retest

### 🎯 The Scenario

Ab h1↔h2 ke beech **poori path ki bandwidth ghatao** (e.g. baseline se gira kar **10 Mbit**) aur Scenario A wala test dobara chala kar **before/after** compare karo. Bonus: latency aur thoda packet loss bhi introduce karke dekho throughput par kya asar padta hai.

### 📋 Requirements

  1. Router ke `r-h2` interface par egress rate **~10 Mbit** cap karo (TBF ya HTB).
  2. iperf3 dobara → throughput ab ~10 Mbit ke aas-paas honi chahiye (na ki baseline).
  3. **Bonus:** `netem` se `delay 100ms` \+ `loss 2%` add karo, TCP throughput par effect note karo.
  4. Shaping hatao (cleanup) aur confirm karo baseline wapas aa gaya.



> Note: yeh `r-h2` egress shape karta hai = **h1→h2** direction. h2→h1 (`-R`) ko ghatana ho to `r-h1` par shape karo.

### ✅ Success Criteria

  * Cap lagne ke baad `iperf3 -c ... -p 5201` ~10 Mbit (±) dikhaye.
  * `tc -s qdisc show dev r-h2` mein sent bytes / drops dikhein.
  * netem add karne par latency/loss reflect ho (ping RTT badhe), TCP throughput aur gire.
  * qdisc delete karne par baseline restore.



### 💡 Hints

**Hint 1 — Soch**

  * "Pure path ko slow karo" = ek interface ki **egress** par flat rate cap. Sabse seedha tool **TBF (Token Bucket Filter)** hai — ek rate, ek burst.
  * Shaping hamesha **egress** par; isliye choke point woh interface hai jahaan se data **nikal** raha hai us direction mein (h1→h2 = router ka `r-h2`).
  * Latency/loss alag cheez hai (bandwidth nahi) — uske liye **netem**. TCP latency aur loss dono se throughput girता hai (congestion control).

**Hint 2 — Toolbox**

  * Flat cap (TBF): `tc qdisc add dev r-h2 root tbf rate 10mbit burst 32kbit latency 400ms`.
  * Inspect: `tc -s qdisc show dev r-h2` (sent/dropped).
  * netem (delay+loss): `tc qdisc add dev r-h2 root netem delay 100ms loss 2%` — **par** root par ek hi qdisc; rate + netem ek saath chahiye to netem ko TBF ke neeche lagao ya netem ka apna `rate` use karo: `netem delay 100ms loss 2% rate 10mbit`.
  * Remove: `tc qdisc del dev r-h2 root`.
  * Retest: wahi iperf3 commands as Scenario A.

**Hint 3 — Skeleton**
    
    
    # 1) flat cap ~10mbit on router egress toward h2
    ip netns exec r tc qdisc add dev r-h2 root tbf rate 10mbit burst 32kbit latency 400ms
    # 2) retest
    ip netns exec h1 iperf3 -c 10.0.2.10 -p 5201 -t 10      # ~10 mbit now
    ip netns exec r  tc -s qdisc show dev r-h2              # sent/drops
    # 3) bonus: latency + loss + rate together (netem)
    ip netns exec r tc qdisc del dev r-h2 root
    ip netns exec r tc qdisc add dev r-h2 root netem delay 100ms loss 2% rate 10mbit
    ip netns exec h1 ping -c5 10.0.2.10                     # RTT ~100ms+
    ip netns exec h1 iperf3 -c 10.0.2.10 -p 5201 -t 10      # throughput aur gira
    # 4) cleanup
    ip netns exec r tc qdisc del dev r-h2 root
    

Details → Appendix B.

* * *

## 3\. Scenario C — Per-port differential shaping (one slow, one fast)

### 🎯 The Scenario

Yeh lab ka core challenge: **same src→dst host pair, par alag ports ko alag bandwidth.** Specifically (h1 → h2):

  * Port **5201** ko **slow** karo — e.g. cap **5 Mbit**.
  * Port **5202** ko **fast** rakho/badhao — e.g. **50 Mbit**.
  * Baaki sab traffic ek default class mein.



iperf3 se dono ports ko **ek saath** ya alag-alag measure karke prove karo ki 5201 slow hai aur 5202 fast.

### 📋 Requirements

  1. Router `r-h2` par ek **classful HTB** qdisc.
  2. Do classes: ek 5 Mbit (port 5201 ke liye), ek 50 Mbit (port 5202 ke liye), plus ek default class.
  3. **Filters** jo destination port ke hisaab se traffic ko sahi class mein bhejein.
  4. Verify: 5201 ~5 Mbit, 5202 ~50 Mbit (per-class stats bhi dekho).



> **Direction nuance:** h1→h2 data ka **destination port** = iperf server ka port (5201/5202). Isliye `r-h2` egress par **`match ip dport<port>`** sahi rahega. Agar reverse (`-R`) test karoge to data h2→h1 jaata hai aur server port ab **source port** ban jaata hai — tab `r-h1` par `match ip sport` chahiye. (Pehle forward test karo.)

### ✅ Success Criteria

  * `iperf3 -c 10.0.2.10 -p 5201` ~**5 Mbit**.
  * `iperf3 -c 10.0.2.10 -p 5202` ~**50 Mbit**.
  * `tc -s class show dev r-h2` mein har class ke alag sent-bytes/rate dikhein (5201 class throttled, 5202 class zyada).



### 💡 Hints

**Hint 1 — Soch**

  * Flat cap (TBF) sab traffic ko ek jaisa treat karta hai — yahaan **per-port differentiation** chahiye, isliye **classful** qdisc (**HTB**) use karo.
  * HTB mein ek **root** , uske neeche **classes** (har ek ki apni rate/ceil), aur **filters** jo packets ko class mein daalte hain (port ke basis par).
  * `rate` = guaranteed minimum, `ceil` = max allowed (borrow). Slow port ka ceil chhota, fast port ka ceil bada.
  * Packet ko port se class mein bhejne ke liye **u32 filter** `ip dport` match karta hai.

**Hint 2 — Toolbox**

  * Root: `tc qdisc add dev r-h2 root handle 1: htb default 30`.
  * Parent class (total): `tc class add dev r-h2 parent 1: classid 1:1 htb rate 100mbit`.
  * Slow class: `... classid 1:10 htb rate 5mbit ceil 5mbit`.
  * Fast class: `... classid 1:20 htb rate 50mbit ceil 50mbit`.
  * Default class: `... classid 1:30 htb rate 10mbit ceil 100mbit`.
  * Filters (dport → class): `tc filter add dev r-h2 parent 1: protocol ip prio 1 u32 match ip dport 5201 0xffff flowid 1:10` (5202 → 1:20).
  * Verify: `tc -s class show dev r-h2`, `tc filter show dev r-h2`.
  * Optional smoothing: har leaf class ke neeche `sfq` qdisc.

**Hint 3 — Skeleton**
    
    
    DEV=r-h2   # router egress toward h2 (h1->h2 direction)
    ip netns exec r tc qdisc add dev $DEV root handle 1: htb default 30
    ip netns exec r tc class add dev $DEV parent 1:  classid 1:1  htb rate 100mbit
    ip netns exec r tc class add dev $DEV parent 1:1 classid 1:10 htb rate 5mbit  ceil 5mbit    # SLOW :5201
    ip netns exec r tc class add dev $DEV parent 1:1 classid 1:20 htb rate 50mbit ceil 50mbit   # FAST :5202
    ip netns exec r tc class add dev $DEV parent 1:1 classid 1:30 htb rate 10mbit ceil 100mbit  # default
    ip netns exec r tc filter add dev $DEV parent 1: protocol ip prio 1 u32 match ip dport 5201 0xffff flowid 1:10
    ip netns exec r tc filter add dev $DEV parent 1: protocol ip prio 1 u32 match ip dport 5202 0xffff flowid 1:20
    # test
    ip netns exec h1 iperf3 -c 10.0.2.10 -p 5201 -t 10   # ~5 mbit
    ip netns exec h1 iperf3 -c 10.0.2.10 -p 5202 -t 10   # ~50 mbit
    ip netns exec r  tc -s class show dev $DEV
    # cleanup: ip netns exec r tc qdisc del dev r-h2 root
    

Details → Appendix C.

* * *

## 4\. Scenario D — Chaos! Fault injection & troubleshooting

### 🎯 The Scenario

**Yeh ek troubleshooting challenge hai.** Instructor (ya ek script) topology mein **ek (ya zyada) fault** inject karega — kuch toot jaayega: ping fail, ya iperf fail, ya throughput achaanak girा hua. **Candidate ko bina poochhe diagnose karke fix karna hai** , aur batana hai _root cause kya tha_.

Faults aise hote hain (instructor inme se chunega — candidate ko nahi pata kaunsa):

  * Default route gayab / galat.
  * Router par `ip_forward` band.
  * Firewall ne port 5201 DROP kar diya (par ping chal raha).
  * `netem` se bhaari loss/delay (throughput tanki hui).
  * MTU mismatch (chhota ping chale, bada transfer atke).
  * Ek interface `down`.
  * Galat subnet mask / galat IP / duplicate IP.
  * Purana `tbf` cap reh gaya (1 mbit) — "internet slow hai" type complaint.
  * iperf3 server us port par chal hi nahi raha (connection refused vs timeout).



> Setup: candidate ko **known-good topology** do (Section 0 script). Phir instructor `inject-fault.sh` chalata hai (Appendix Z). Candidate `fix` karke `verify` karta hai (ping + iperf3 dono pass).

### 📋 Requirements (candidate ke liye)

  1. Fault ke baad: **symptom** clearly describe karo (kya kaam karta hai, kya nahi).
  2. **Layer-by-layer** diagnose karo (L1 → L7), assumptions mat banao — observe karo.
  3. **Root cause** identify karo aur **fix** karo (minimal change).
  4. **Verify** : `ping` \+ `iperf3` dono green; aur batao agar koi side-effect tha.



### ✅ Success Criteria

  * h1 ↔ h2 ping works, aur `iperf3 -c 10.0.2.10 -p 5201` healthy throughput deta hai (ya jitni expected ho).
  * Candidate ek-do line mein root cause + fix explain kar sake.



### 💡 Hints (methodology — yeh sab faults par lagti hai)

**Hint 1 — Troubleshooting mindset**

  * **Symptom pehle pin karo:** Kya ping chalta hai? Same-subnet chalta hai par cross-subnet nahi? Ping chalta hai par iperf nahi? Throughput slow hai par connect ho raha? Har answer alag layer ki taraf ishara karta hai.
  * **Bottom-up ya top-down** — ek direction pakdo. Networking mein bottom-up (L1→L4) reliable hai: 
    1. **L1/L2 link:** interface up hai? errors/drops? (`ip -br link`, `ip -s link`)
    2. **L3 addressing/route:** sahi IP/mask? default route? router par forwarding? (`ip addr`, `ip route`, `ip neigh`, `/proc/sys/net/ipv4/ip_forward`)
    3. **Reachability:** `ping` (small), `traceroute` — kahaan tak pahunchta hai?
    4. **L4/firewall:** port khula hai? server listen kar raha? DROP rule? (`ss -tlnp`, `nft list ruleset`/`iptables-save`)
    5. **Shaping:** koi `tc` qdisc to nahi laga jo throttle kar raha? (`tc -s qdisc show`)
    6. **MTU:** bada packet atak raha? (`ping -M do -s 1472`)
  * **Change ek baar mein ek** — fix karo, test karo, phir agla. Random changes se naye faults aate hain.

**Hint 2 — Symptom → kahaan dekhna hai (decision table)**

Symptom| Sabse pehle yeh check karo  
---|---  
Kuch bhi ping nahi (cross-subnet)| `ip route` (default gw), router `ip_forward`, interface up  
Ping chale par iperf "Connection refused"| server us port par chal raha? `ss -tlnp` on h2  
Ping chale par iperf "timeout"/hang| firewall DROP? `nft list ruleset` / `iptables-save` on router  
Throughput bahut slow (par connect ho raha)| `tc -s qdisc show` (purana tbf/htb?), `netem` loss/delay?  
Small ping OK, bada transfer atke| **MTU** mismatch: `ip link` MTU, `ping -M do -s <big>`  
Intermittent / packet loss| `ip -s link` (errors/drops), `netem loss`, duplicate IP (`ip neigh`, arping)  
Ek host hi reachable nahi| uska IP/mask sahi? `ip addr`, link up?  
  
**Hint 3 — Diagnostic command toolbox**
    
    
    # Link layer
    ip -br link ; ip -s link show <dev>        # up? errors/drops?
    # Addressing & routing
    ip addr ; ip route ; ip neigh
    cat /proc/sys/net/ipv4/ip_forward          # router forwarding (1=on)
    # Reachability
    ping -c3 <ip> ; ping -c3 -s 1472 -M do <ip> ; traceroute <ip>
    # Ports / listeners / firewall
    ss -tlnp                                   # kaun kis port par sun raha
    nft list ruleset ; iptables-save           # drop/reject rules
    # Shaping
    tc qdisc show dev <dev> ; tc -s qdisc show dev <dev> ; tc class show dev <dev>
    # Packet truth (capture at both ends — Section P of interfaces lab)
    tcpdump -ni <dev> host 10.0.2.10
    # App
    iperf3 -c 10.0.2.10 -p 5201 -t 5
    

Fault-specific fixes → Appendix D (spoilers). Pehle khud dhoondo!

* * *

## 5\. Appendix: Solution Sketches (spoilers!)

> ⚠️ Pehle khud karo. Samajh kar, ratta nahi.

**Appendix A — Baseline iperf3**
    
    
    ip netns exec h2 iperf3 -s -p 5201 -D
    ip netns exec h2 iperf3 -s -p 5202 -D
    ip netns exec h1 iperf3 -c 10.0.2.10 -p 5201 -t 10
    ip netns exec h1 iperf3 -c 10.0.2.10 -p 5202 -t 10
    ip netns exec h1 iperf3 -c 10.0.2.10 -p 5201 -u -b 200M -t 10   # UDP loss/jitter
    ip netns exec h1 iperf3 -c 10.0.2.10 -p 5201 -R -t 10           # reverse
    # veth pairs par baseline bahut high (multi-Gbit) aata hai — yeh expected hai (software).
    

**Appendix B — Reduce bandwidth (TBF + netem)**
    
    
    # flat cap
    ip netns exec r tc qdisc add dev r-h2 root tbf rate 10mbit burst 32kbit latency 400ms
    ip netns exec h1 iperf3 -c 10.0.2.10 -p 5201 -t 10     # ~9.x mbit
    ip netns exec r tc -s qdisc show dev r-h2
    # latency+loss+rate
    ip netns exec r tc qdisc del dev r-h2 root
    ip netns exec r tc qdisc add dev r-h2 root netem delay 100ms loss 2% rate 10mbit
    ip netns exec h1 ping -c5 10.0.2.10                    # RTT ~100ms
    ip netns exec h1 iperf3 -c 10.0.2.10 -p 5201 -t 10     # < 10mbit (loss+RTT hits TCP)
    # cleanup
    ip netns exec r tc qdisc del dev r-h2 root
    

**Appendix C — Per-port HTB**
    
    
    DEV=r-h2
    ip netns exec r tc qdisc add dev $DEV root handle 1: htb default 30
    ip netns exec r tc class add dev $DEV parent 1:  classid 1:1  htb rate 100mbit
    ip netns exec r tc class add dev $DEV parent 1:1 classid 1:10 htb rate 5mbit  ceil 5mbit
    ip netns exec r tc class add dev $DEV parent 1:1 classid 1:20 htb rate 50mbit ceil 50mbit
    ip netns exec r tc class add dev $DEV parent 1:1 classid 1:30 htb rate 10mbit ceil 100mbit
    ip netns exec r tc filter add dev $DEV parent 1: protocol ip prio 1 u32 match ip dport 5201 0xffff flowid 1:10
    ip netns exec r tc filter add dev $DEV parent 1: protocol ip prio 1 u32 match ip dport 5202 0xffff flowid 1:20
    # optional fairness within class
    ip netns exec r tc qdisc add dev $DEV parent 1:10 handle 10: sfq perturb 10
    ip netns exec r tc qdisc add dev $DEV parent 1:20 handle 20: sfq perturb 10
    # verify
    ip netns exec h1 iperf3 -c 10.0.2.10 -p 5201 -t 10   # ~5 mbit
    ip netns exec h1 iperf3 -c 10.0.2.10 -p 5202 -t 10   # ~50 mbit
    ip netns exec r tc -s class show dev $DEV
    

**Appendix D — Chaos faults: symptom → root cause → fix**

#| Fault (instructor injects)| Symptom| Root cause| Fix  
---|---|---|---|---  
1| `ip netns exec h1 ip route del default`| cross-subnet ping fail, same-subnet ok| missing default route| `ip netns exec h1 ip route add default via 10.0.1.1`  
2| `ip netns exec r sysctl -w net.ipv4.ip_forward=0`| h1↔h2 dead, but each reaches its own gw| router forwarding off| set `ip_forward=1`  
3| router DROP on 5201: `nft`/`iptables -A FORWARD -p tcp --dport 5201 -j DROP`| ping ok, iperf 5201 **hangs/timeout** , 5202 ok| firewall drop| remove the DROP rule  
4| `tc qdisc add dev r-h2 root netem loss 40% delay 200ms`| connects but throughput tiny/unstable| netem chaos| `tc qdisc del dev r-h2 root`  
5| `ip netns exec h2 ip link set h2-r mtu 600` (or 1400 mismatch)| small ping ok, big transfer/iperf stalls| MTU mismatch| restore MTU 1500 both ends; verify `ping -M do -s 1472`  
6| `ip netns exec r ip link set r-h2 down`| total loss toward h2| interface down| `ip link set r-h2 up`  
7| `ip netns exec h2 ip addr flush dev h2-r; ip addr add 10.0.2.10/25 dev h2-r`| partial reachability / route oddities| wrong mask| re-add `/24` correctly  
8| leftover `tc qdisc add dev r-h2 root tbf rate 1mbit ...`| "everything slow" ~1mbit| stale shaper| `tc qdisc del dev r-h2 root`  
9| stop iperf server on 5201| iperf "Connection refused" (instant)| no listener| start `iperf3 -s -p 5201` on h2  
10| `ip netns exec h1 ip neigh add 10.0.1.1 lladdr 00:11:22:33:44:55 nud permanent`| cross-subnet dead, gw "up"| bad static ARP| `ip neigh del 10.0.1.1 dev h1-r` (let ARP relearn)  
  
**Key tell-tales:** _refused_ = no listener (L4 app); _timeout/hang_ = firewall drop or routing; _slow but works_ = `tc`/`netem`; _small ok big fail_ = MTU; _one direction only_ = asymmetric route/shaper on one interface.

* * *

## 6\. Appendix Z: Instructor Fault-Injection & Reset Scripts

> Instructor ke liye. Candidate ko yeh mat dikhao jab tak woh solve na kar le. 🙂

### Z.1 — Reset to known-good (teardown + rebuild)
    
    
    #!/usr/bin/env bash
    # reset-lab.sh — clears any tc/firewall faults and rebuilds clean topology
    for ns in h1 r h2; do sudo ip netns del $ns 2>/dev/null || true; done
    sleep 1
    bash lab-setup.sh        # Section 0 ka setup script
    # restart iperf servers
    sudo ip netns exec h2 iperf3 -s -p 5201 -D
    sudo ip netns exec h2 iperf3 -s -p 5202 -D
    echo "Clean lab ready."
    

### Z.2 — Random fault injector
    
    
    #!/usr/bin/env bash
    # inject-fault.sh — picks ONE random fault. Don't reveal output to candidate.
    FAULT=$(( (RANDOM % 10) + 1 ))
    case $FAULT in
     1) sudo ip netns exec h1 ip route del default ;;
     2) sudo ip netns exec r sysctl -w net.ipv4.ip_forward=0 >/dev/null ;;
     3) sudo ip netns exec r iptables -A FORWARD -p tcp --dport 5201 -j DROP ;;
     4) sudo ip netns exec r tc qdisc add dev r-h2 root netem loss 40% delay 200ms ;;
     5) sudo ip netns exec h2 ip link set h2-r mtu 600 ;;
     6) sudo ip netns exec r ip link set r-h2 down ;;
     7) sudo ip netns exec h2 sh -c 'ip addr flush dev h2-r; ip addr add 10.0.2.10/25 dev h2-r; ip link set h2-r up; ip route add default via 10.0.2.1' ;;
     8) sudo ip netns exec r tc qdisc add dev r-h2 root tbf rate 1mbit burst 16kbit latency 400ms ;;
     9) sudo ip netns exec h2 pkill -f 'iperf3 -s -p 5201' ;;
     10) sudo ip netns exec h1 ip neigh replace 10.0.1.1 lladdr 00:11:22:33:44:55 dev h1-r nud permanent ;;
    esac
    echo "A fault has been injected. Candidate: diagnose & fix. (instructor note: fault #$FAULT)"
    

> **Tip for instructor:** badhaane ke liye **do faults ek saath** inject karo (e.g. 3 + 8) — candidate ko "ek fix ke baad bhi problem" wali real-world feel milegi. Har round ke baad `reset-lab.sh`.

### Z.3 — Quick verify (candidate/instructor)
    
    
    sudo ip netns exec h1 ping -c2 10.0.2.10 && \
    sudo ip netns exec h1 iperf3 -c 10.0.2.10 -p 5201 -t 5
    

* * *

## 7\. Reference Links

> Offline-likha hai — links verify kar lein.

  * iperf3 user docs — https://iperf.fr/iperf-doc.php
  * iperf3 (official, esnet) — https://software.es.net/iperf/
  * `tc` man page — https://man7.org/linux/man-pages/man8/tc.8.html
  * `tc-htb` (classful shaping) — https://man7.org/linux/man-pages/man8/tc-htb.8.html
  * `tc-tbf` (token bucket) — https://man7.org/linux/man-pages/man8/tc-tbf.8.html
  * `tc-netem` (delay/loss/reorder) — https://man7.org/linux/man-pages/man8/tc-netem.8.html
  * `tc-u32` (packet classifier/filters) — https://man7.org/linux/man-pages/man8/tc-u32.8.html
  * Linux Advanced Routing & Traffic Control (LARTC) — https://lartc.org/howto/
  * `ss` man page — https://man7.org/linux/man-pages/man8/ss.8.html
  * Network namespaces — https://man7.org/linux/man-pages/man8/ip-netns.8.html



* * *

_Pehle baseline naapo, phir ghatao/badhao, phir per-port differentiate karo — aur ant mein chaos ko fix karke samjho ki "kaise socha jaata hai". Troubleshooting ek skill hai: symptom → layer → tool → ek change → verify. Keyboard par karo! 🧠🛠️_
