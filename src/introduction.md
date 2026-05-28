# Linux Networking Labs — keenable aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa

Welcome! Yeh ek **hands-on, scenario-driven Linux networking course** hai — Hinglish (Hindi + English) mein, taaki concepts aasaani se samajh aayein aur commands/config English mein clean rahein. Sab kuch **stock Linux kernel** features par chalta hai (network namespaces, iproute2, OVS, FRR, nftables, strongSwan, OpenVPN, OpenSSL) — koi exotic software nahi.

## Course philosophy: **build it → break it → fix it → explain it**

Har lab **scenario-based** hai. Aapko poora solution spoon-feed nahi milta — ek problem (🎯), requirements (📋), aur success criteria (✅) milte hain, phir **progressive hints** (Hint 1 → 2 → 3, collapsible). Solutions aur instructor fault-injection scripts har lab ke **Appendix** mein hain. Pehle khud try karo, atko to hint kholo.

## Suggested order

  1. **Primer — Networking Basics** (concepts: bridge/switch, MAC/IP, subnetting, ping, common protocols)
  2. **Lab 1 — Linux Networking Services** (router, NAT, Squid proxy, firewall, HTTP/API, mail, load balancers, API gateway)
  3. **Lab 2 — Linux Interfaces** (veth, bridge + STP, VLANs, bonds + LACP, tap/tun, macvlan/ipvlan, packet capture)
  4. **Lab 3 — Bandwidth, Shaping & Chaos** (iperf3, tc/tbf/htb/netem, per-port shaping, fault-injection troubleshooting)
  5. **Lab 4 — Tunnels, Overlays, DNS & DHCP** (GRE, VXLAN, WireGuard, dnsmasq DHCP/DNS, troubleshooting)
  6. **Lab 5 — VPNs** (IPSec site-to-site with strongSwan; SSL/TLS VPN with OpenVPN; sample server/client configs)
  7. **Lab 6 — Open vSwitch, OVN, OpenFlow/NetFlow** (VLANs, bonds/LACP, OpenFlow rules, flow export, QoS)
  8. **Lab 7 — Routing + Firewalling** (FRR OSPF/BGP; nftables/iptables; conntrack deep-dive)
  9. **Lab 8 — TLS/PKI & Certificates** (build a CA, chains, mTLS, ACME)
  10. **Final Hands-On Test** (4-hour capstone: setup + troubleshooting + MCQs)



## Lab environment

Har lab single laptop par chal jaata hai using **network namespaces** (`ip netns`) — RAM-friendly aur fast. Kuch labs (multi-router FRR, IPSec/OpenVPN daemons, OVN) ke liye **VMs/containers** zyada clean hote hain — har lab apne Setup section mein bataata hai.

**Distros:** Ubuntu 22.04/24.04 ya Rocky Linux 9. Commands dono ke liye diye gaye hain (apt vs dnf, ufw vs firewalld, Netplan vs nmcli).

> **Reference links note:** Yeh content offline likha gaya — har lab ke end ke reference links ko khud verify kar lein.

## How to use this book

  * **Search:** upar search icon — kisi bhi topic ko turant dhoondo.
  * **Collapsible hints:** chapters mein `▶` triangles (HTML `<details>`) — click karke kholें. (mdBook + most browsers mein render hote hain.)
  * **Comment / suggest changes:** har page ke **niche ek comments section** hai (GitHub se sign-in karke). Bigger edits ke liye upar-right **✏️ "edit"** icon se seedha GitHub par pull request bhej sakte ho. GitHub icon (top-right) repo kholta hai — issues/discussions wahaan.
  * **Free & public:** koi login nahi chahiye padhne ke liye — bas commenting ke liye GitHub account.



Happy learning — keyboard par karo, samjho, todo, fir banao. 🧠🛠️🔐
