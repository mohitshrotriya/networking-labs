# Linux Networking Labs — Scenario & Hints Edition (Hinglish)

> Yeh version **challenge-based** hai. Har lab ek **scenario** (problem) deta hai, kuch **constraints/requirements** , ek **success criteria** (kaise pata chalega ki ho gaya), aur phir **progressive hints** (Hint 1 → 2 → 3) + ek **commands toolbox**. Poora solution upar nahi diya gaya — aapko khud build karna hai. Agar atak jayein, to end mein **Appendix: Solution Sketches** hai self-check ke liye.
> 
> **Kaise use karein:** Pehle scenario padho → khud try karo → atko to Hint 1 kholo → phir Hint 2 → last resort Appendix. Hints ko jaldi mat dekho, sikhne ka maza wahi hai. 🙂

* * *

## Table of Contents

  0. Lab Setup & Conventions
  1. Scenario A — Office Router (gateway, static routes, subnets)
  2. Scenario B — NAT Router (SNAT & DNAT)
  3. Scenario C — Caching Proxy (Squid)
  4. Scenario D — Firewall + API Server + Mail Server
  5. Scenario E — Load Balancers (Nginx / HAProxy)
  6. Scenario F — API Gateway (no auth)
  7. Capstone — Sab kuch jod do
  8. Appendix: Solution Sketches (spoilers!)
  9. Reference Links



* * *

## 0\. Lab Setup & Conventions

### Environment (koi bhi chunें)

  * **VMs:** VirtualBox/KVM par 3–4 chhoti Ubuntu 22.04/24.04 ya Rocky 9 VMs.
  * **Network namespaces:** Ek hi laptop par `ip netns` se topology — fast aur RAM-friendly (Scenario A ke liye perfect).
  * **Containers:** LXD/Podman (networking thoda alag).



### Distro cheat sheet

Kaam| Ubuntu| Rocky  
---|---|---  
Install| `sudo apt install <pkg>`| `sudo dnf install <pkg>`  
Firewall| `ufw` / `nftables`| `firewalld`  
Services| `systemctl`| `systemctl`  
  
### Ground rules

  * Sab commands `sudo`/root se.
  * IPs example hain — apne hisaab se adjust karein.
  * **Remote machine par firewall on karne se pehle SSH (22) allow karna na bhoolें** — warna lock out!



### Warm-up (yeh khud kar lo)
    
    
    ip -br addr ; ip route ; ss -tlnp ; uname -r ; cat /proc/sys/net/ipv4/ip_forward
    

* * *

## 1\. Scenario A — Office Router (gateway, static routes, subnets)

### 🎯 The Scenario

Aapke office mein do departments hain, dono alag subnet par:

  * **Sales:** `10.10.1.0/24` — ek machine **PC-A = 10.10.1.10**
  * **Tech:** `10.10.2.0/24` — ek machine **PC-B = 10.10.2.10**



Internet nahi chahiye. Bas dono departments ek dusre se **baat kar sakein** — beech mein ek **Linux router** baithega. Aur ek teesra subnet **`10.10.3.0/24`** doosre router **R2 (10.10.2.2)** ke peeche hai jahaan tak office router ko pahunchna hai.

### 📋 Requirements / Constraints

  1. Router ke **2 interfaces** honge — har subnet ka **gateway IP** (`.1`).
  2. PC-A aur PC-B ek dusre ko (alag subnet hote hue) ping kar sakein.
  3. Office router ko `10.10.3.0/24` ke liye **static route** chahiye (next-hop = `10.10.2.2`).
  4. Solution reboot ke baad bhi survive kare (**persist**).



### ✅ Success Criteria

  * `ping 10.10.2.10` from PC-A works.
  * `traceroute 10.10.2.10` ka **pehla hop = 10.10.1.1** (router).
  * Router ki `ip route` mein `10.10.3.0/24 via 10.10.2.2` dikhe.



### 💡 Hints

**Hint 1 — Architecture / soch**

  * Alag subnets ke beech traffic ke liye ek device chahiye jo **Layer 3 forwarding** kare. Linux yeh kar sakta hai — bas ek kernel knob ON karna padta hai.
  * Har PC ko apne subnet ke router IP ko **default gateway** banana padega, warna woh "doosra subnet kaise pahunchun" nahi jaanega.
  * Single laptop par poora topology chahiye? **network namespaces** (3 namespaces + veth pairs) sabse साफ tareeka hai.

**Hint 2 — Keywords / commands toolbox**

  * Forwarding knob: `net.ipv4.ip_forward` (dekho `sysctl`).
  * Virtual cable + virtual machines: `ip link add ... type veth peer name ...`, `ip netns add`, `ip link set <dev> netns <ns>`.
  * Address & up: `ip addr add`, `ip link set <dev> up`.
  * Default gateway client par: `ip route add default via <gw>`.
  * Static route router par: `ip route add <network>/<mask> via <next-hop>`.
  * Verify: `ip route`, `traceroute`, `ping`.

**Hint 3 — Step skeleton (fill the blanks)**
    
    
    1. namespaces banao: pcA, router, pcB
    2. veth pairs banao aur unke sire correct namespaces mein daalo
    3. har interface ko IP do + up karo (router ke 2 IPs: .1 dono subnets ke)
    4. router namespace mein ip_forward = 1  set karo   <-- yeh bhoolna mat
    5. pcA / pcB par default gateway set karo (apne .1 ki taraf)
    6. router par 10.10.3.0/24 ka static route via 10.10.2.2
    7. Persist: sysctl.d file + Netplan(Ubuntu) ya nmcli(Rocky)
    

Ab khud commands likho. Atak gaye to Appendix A dekho.

* * *

## 2\. Scenario B — NAT Router (SNAT & DNAT)

### 🎯 The Scenario

Wahi office router. Ab do naye kaam:

  * **(SNAT)** Sales subnet `10.10.1.0/24` ke saare clients ek hi **uplink interface (`eth1`)** ke peeche chhup kar bahar jaayein (jaise ghar ka router — private IPs hide ho jayein).
  * **(DNAT)** Bahar se aane wala traffic jo router ke **port 8080** par aaye, woh internal web server **`10.10.1.20:80`** par forward ho (port forwarding).



### 📋 Requirements

  1. Forwarding ON hona chahiye.
  2. SNAT: dynamic uplink ke liye masquerade, fixed uplink ke liye explicit SNAT — dono samajh ke ek choose karo.
  3. DNAT: outside `:8080` → inside `10.10.1.20:80`, return path bhi kaam kare.
  4. Rules persist karein.



### ✅ Success Criteria

  * Internal client bahar access kare; router par `conntrack -L` mein translation dikhe.
  * Outside se `curl http://<router-uplink-ip>:8080` → internal server ka response.



### 💡 Hints

**Hint 1 — Soch**

  * NAT bhi **forwarding** ke bina kaam nahi karega — pehle wahi knob.
  * SNAT outgoing packet ki **source** badalta hai; DNAT incoming packet ki **destination** badalta hai. Dono alag **NAT chains** par lagते hain.
  * Reply traffic ka khayal **connection tracking** (conntrack) rakhta hai — aapko ulta rule manually nahi banana padta, bas forward allow + NAT chain sahi ho.

**Hint 2 — Toolbox**

  * **iptables** NAT: table `nat`, chains `POSTROUTING` (SNAT/MASQUERADE) aur `PREROUTING` (DNAT). 
    * Targets dhundo: `MASQUERADE`, `SNAT --to-source`, `DNAT --to-destination`.
  * **nftables** : `add table ip nat`, `add chain ... type nat hook postrouting/prerouting ...`, statements `masquerade` / `snat to` / `dnat to`.
  * **firewalld** shortcut: `--add-masquerade`, `--add-forward-port=...`.
  * Inspect: `conntrack -L`, `iptables -t nat -L -nv`, `nft list table ip nat`.

**Hint 3 — Skeleton**
    
    
    SNAT:
      POSTROUTING chain par, oif = eth1, source = 10.10.1.0/24 -> masquerade (ya snat to <fixed-ip>)
    
    DNAT:
      PREROUTING chain par, iif = eth1, tcp dport 8080 -> dnat to 10.10.1.20:80
      FORWARD allow karo internal server tak (agar firewall default-drop hai)
    
    Persist: iptables-persistent / nftables.conf / firewalld --permanent
    

Detailed commands → Appendix B.

* * *

## 3\. Scenario C — Caching Proxy (Squid)

### 🎯 The Scenario

Office ka bandwidth bach-bachao. Ek **Squid forward proxy** lagao jisse:

  * Sirf **office LAN (`10.10.1.0/24`)** ke clients hi proxy use kar sakein (baaki sab deny).
  * Frequently accessed HTTP content **cache** ho jaaye (dobara fast mile).
  * **Bonus:** `facebook.com` aur `tiktok.com` block ho jaayein.



### 📋 Requirements

  1. Squid listen kare apne default port par.
  2. Sirf office subnet allow, baaki deny (ACL order matter karta hai!).
  3. Cache directory initialize ho aur kaam kare.
  4. Do blocked domains.



### ✅ Success Criteria

  * Office client se `curl -x http://<squid>:3128 http://example.com` chale; LAN ke bahar se na chale.
  * `access.log` mein same page dobaar load par **TCP_HIT / TCP_MEM_HIT** dikhe.
  * Blocked sites par "access denied".



### 💡 Hints

**Hint 1 — Soch**

  * Squid ka pura behaviour ek config file se control hota hai. ACLs **upar se neeche** evaluate hoti hain — pehla match jeet jaata hai, isliye `allow` aur `deny` ka **order** crucial hai.
  * Cache directory ko service start se pehle **initialize** karna padta hai (warna Squid complain karega).
  * HTTPS encrypted hota hai — uska content by default cache nahi hota (sirf tunnel). Caching verify HTTP par karo.

**Hint 2 — Toolbox**

  * Config file: `/etc/squid/squid.conf`. Directives dhundo: `http_port`, `acl ... src ...`, `acl ... dstdomain ...`, `http_access allow/deny`, `cache_dir`, `cache_mem`, `visible_hostname`.
  * Cache init: `squid -z`.
  * Service: `systemctl enable --now squid`, reload after edits.
  * Logs: `/var/log/squid/access.log` (live: `tail -f`). HIT/MISS keywords dekho.
  * Client side: `curl -x http://<proxy>:3128 ...` ya `http_proxy` env var.
  * Firewall: port `3128` open karo.

**Hint 3 — Skeleton**
    
    
    1. install squid
    2. backup squid.conf, phir:
         - http_port 3128
         - acl office_lan src 10.10.1.0/24
         - acl blocked dstdomain .facebook.com .tiktok.com
         - http_access deny blocked
         - http_access allow office_lan
         - http_access deny all          <-- order important
         - cache_dir ufs /var/spool/squid 1000 16 256
    3. squid -z ; enable --now
    4. firewall: open 3128
    5. test + tail access.log (HIT/MISS)
    

Full config → Appendix C.

* * *

## 4\. Scenario D — Firewall + API Server + Mail Server

### 🎯 The Scenario

Ek hardened office server chahiye jo:

  * **Default-deny firewall** chalaye — sirf zaroori ports khule (SSH, HTTP, API, SMTP).
  * Ek **JSON API server** serve kare with endpoints `/api/health` aur `/api/time`, jo reboot ke baad bhi auto-start ho (service ban kar).
  * Ek **internal SMTP mail server** (Postfix) chale jo office LAN se mail relay kare, aur local delivery test ho jaaye.



### 📋 Requirements

  1. Firewall: incoming default deny, SSH (22) khula, plus HTTP(80) + API(5000) + SMTP(25).
  2. API: Python (Flask+Gunicorn) ya koi bhi stack, **systemd service** banao.
  3. Mail: Postfix `mynetworks` mein office LAN, local mailbox delivery verify.



### ✅ Success Criteria

  * `ufw status` / `firewall-cmd --list-all` mein sirf allowed ports.
  * `curl http://localhost:5000/api/health` → `{"status":"ok",...}`; reboot ke baad bhi service up.
  * `echo ... | mail -s test user@localhost` → mail log mein delivered; mailbox mein dikhe.



### 💡 Hints

**Hint 1 — Soch**

  * Firewall ka mantra: **default deny incoming** , phir selectively allow. SSH pehle allow karo warna khud bahar ho jaoge.
  * API ko "hamesha chalti rahe + crash par restart" banane ke liye use process manager — Linux par yeh **systemd unit** hota hai (`Restart=always`).
  * Postfix mein "kaun relay kar sakta hai" `mynetworks` decide karta hai; "kaunse domain ki mail local accept hogi" `mydestination`.

**Hint 2 — Toolbox**

  * Firewall: `ufw default deny incoming`, `ufw allow <port>/tcp`, `ufw enable`; ya `firewall-cmd --add-service/--add-port --permanent` \+ `--reload`.
  * API stack: `flask`, `gunicorn --bind 0.0.0.0:5000 app:app`.
  * systemd unit fields dhundo: `[Service] ExecStart=`, `WorkingDirectory=`, `Restart=`, `[Install] WantedBy=multi-user.target`; phir `daemon-reload` \+ `enable --now`.
  * Mail: install `postfix` \+ `mailutils`/`mailx`. Config `/etc/postfix/main.cf` keys: `myhostname`, `mydomain`, `inet_interfaces`, `mydestination`, `mynetworks`.
  * Test mail: `mail -s ...`, logs `/var/log/mail.log` (Ubuntu) / `/var/log/maillog` (Rocky). Manual: `telnet localhost 25` → `EHLO/MAIL FROM/RCPT TO/DATA/QUIT`.

**Hint 3 — Skeleton**
    
    
    FIREWALL: default deny in -> allow 22 -> enable -> allow 80,5000,25
    API:      app.py (2 routes) -> gunicorn bind 5000 -> systemd unit -> enable --now -> curl test
    MAIL:     install postfix -> set myhostname/mynetworks(10.10.1.0/24)/mydestination
              -> enable --now -> open 25 -> send test mail -> check log + mailbox
    

Details → Appendix D.

* * *

## 5\. Scenario E — Load Balancers (Nginx / HAProxy)

### 🎯 The Scenario

Ek web app par load badh raha hai. Do backend servers ke beech traffic **distribute** karo aur **fault-tolerance** lao — agar ek backend mar jaaye, traffic automatically dusre par jaaye.

Backends test ke liye: do simple HTTP servers — **Server-1 (port 8001)** aur **Server-2 (port 8002)** — har ek apna naam return kare.

Do alag tools se solve karo:

  * **(E1)** Nginx ko load balancer banao (round-robin), aur ek aisa mode bhi try karo jisme same client baar-baar **same backend** par jaaye (sticky).
  * **(E2)** HAProxy se load balance + **health check** \+ ek **stats dashboard**.



### 📋 Requirements

  1. Round-robin distribution clearly dikhe (request alternate karein).
  2. HAProxy mein health check ho; ek backend band karo to LB use dead server ko skip kare.
  3. HAProxy stats page accessible ho.



### ✅ Success Criteria

  * `for i in $(seq 1 6); do curl -s http://localhost/; done` → SERVER 1 / SERVER 2 alternate.
  * Ek backend kill karo → LB sirf zinda backend ko bheje (no errors).
  * HAProxy: `http://<ip>:8404/stats` dashboard khule.



### 💡 Hints

**Hint 1 — Soch**

  * LB ek **reverse proxy** hai jo ek "pool of backends" ke saamne baithta hai. Aapko (a) backend pool define karna hai, (b) ek listening frontend, aur (c) ek balancing algorithm.
  * "Same client → same backend" ke liye ek **session-affinity/sticky** algorithm chahiye (hash-based).
  * Fault tolerance = LB ko backend ki **health** check karni aati ho.

**Hint 2 — Toolbox**

  * Dummy backends: `python3 -m http.server <port>` ek folder mein jisme `index.html` ho.
  * **Nginx:** `upstream <name> { server ...; server ...; }` \+ `server { listen 80; location / { proxy_pass http://<name>; } }`. Algorithms: default round-robin, `least_conn`, `ip_hash` (sticky), `weight=`. Ubuntu par default site hata do (port 80 clash).
  * **HAProxy:** `/etc/haproxy/haproxy.cfg` — sections `frontend`, `backend`, `listen`. Keywords: `bind`, `default_backend`, `balance roundrobin`, `server s1 ... check`, `option httpchk`, stats: `stats enable`, `stats uri`.
  * Validate config: `nginx -t`, `haproxy -c -f <file>`.

**Hint 3 — Skeleton**
    
    
    Backends: start 2x python http.server (8001, 8002) with distinct index.html
    
    Nginx LB:
      upstream pool { server 127.0.0.1:8001; server 127.0.0.1:8002; }
      server { listen 80; location / { proxy_pass http://pool; } }
      (sticky: add ip_hash; inside upstream)
    
    HAProxy:
      frontend http_in -> bind *:8080 -> default_backend web
      backend web -> balance roundrobin -> option httpchk GET / -> server s1/s2 ... check
      listen stats -> bind *:8404 -> stats enable -> stats uri /stats
    

Full configs → Appendix E.

* * *

## 6\. Scenario F — API Gateway (no auth)

### 🎯 The Scenario

Microservices aa gaye. Ek **single entry point (API gateway)** banao jo path ke hisaab se route kare:

  * `/api/users/*` → **users-service (port 9001)**
  * `/api/orders/*` → **orders-service (port 9002)**
  * `/healthz` → gateway khud `200 OK` de
  * Koi aur path → `404` JSON error
  * **Bonus:** har client IP par simple **rate limiting** (e.g. ~10 req/s).



Authentication abhi nahi (woh next stage). Gateway abhi "open" rahega.

### 📋 Requirements

  1. Path-based routing (do services).
  2. Gateway apna health endpoint de.
  3. Unknown route par clean 404.
  4. Rate limit lagao aur burst par `503` dikhe.



### ✅ Success Criteria

  * `curl :8000/api/users/` → users JSON; `/api/orders/` → orders JSON.
  * `/healthz` → ok; `/random` → 404.
  * Tez loop bhejo → kuch requests `503`.



### 💡 Hints

**Hint 1 — Soch**

  * API gateway bhi ek **reverse proxy** hi hai, par yahaan focus **path-based routing** \+ cross-cutting concerns (rate limit, headers) par hai.
  * Har service ke liye ek alag "upstream", aur har path ke liye ek alag location block jo us upstream par `proxy_pass` kare.
  * Rate limiting Nginx ek "zone" (memory + rate) define karke deta hai, phir use location par apply karte ho.

**Hint 2 — Toolbox**

  * Dummy services: `python3 -m http.server 9001` / `9002`.
  * Nginx directives: `upstream`, `location /api/users/ { proxy_pass http://users_svc/; }` (trailing slash ka matlab samjho — yeh path rewrite karta hai).
  * Rate limit: `limit_req_zone $binary_remote_addr zone=<name>:10m rate=10r/s;` \+ `limit_req zone=<name> burst=20 nodelay;`.
  * Fixed responses: `return 200 "..."` / `return 404 '{"error":"..."}'` \+ `add_header Content-Type ...`.
  * Headers inject: `proxy_set_header X-Gateway ...`.

**Hint 3 — Skeleton**
    
    
    limit_req_zone ... zone=apilimit rate=10r/s;
    upstream users_svc  { server 127.0.0.1:9001; }
    upstream orders_svc { server 127.0.0.1:9002; }
    server {
      listen 8000;
      location /api/users/  { limit_req zone=apilimit burst=20 nodelay; proxy_pass http://users_svc/; }
      location /api/orders/ { ... proxy_pass http://orders_svc/; }
      location = /healthz   { return 200 "gateway-ok\n"; }
      location /            { return 404 '{"error":"unknown route"}'; }
    }
    

Full config → Appendix F.

* * *

## 7\. Capstone — Sab kuch jod do

### 🎯 The Challenge

Ab in tukdon ko ek **mini office network** mein stitch karo. Suggested flow:
    
    
    [Clients 10.10.1.0/24]
          |
       (Router + NAT + Firewall)   <-- Scenario A + B + D
          |  internal services:
          |    - Squid proxy (C)        clients ka web traffic
          |    - Load balancer (E)  -->  backend web/API pool
          |    - API gateway (F)   -->  users-svc / orders-svc
          |    - Mail server (D)
    

### Apne aap se poochho (design questions)

  1. Router par NAT aur firewall dono honge — **rule order** kya hoga (NAT vs filter)? Kya conflict ho sakta hai?
  2. Clients ko Squid ke through bhejna **mandatory** banana ho to (transparent proxy)? Kaunsi NAT redirect chahiye?
  3. Load balancer ko gateway ke **piche** rakhein ya **aage**? Dono ke trade-off?
  4. Firewall mein gateway/LB/proxy ke ports kaise expose karoge bina baaki sab khole?
  5. Reboot ke baad poora stack auto-up ho — kaunse cheezen persist karni padengi (sysctl, routes, nft/iptables, services)?



> Iska koi single "right" answer nahi — yahi engineering judgement hai. Apna diagram banao, justify karo, implement karo, aur `tcpdump`/`curl`/`traceroute` se prove karo ki traffic expected path se ja raha hai.

### Verification ideas
    
    
    ss -tlnp                       # har service apne port par?
    sudo tcpdump -i any port 80    # traffic kis raaste ja raha?
    traceroute <target>            # hops expected hain?
    curl -v <endpoint>             # response + headers (X-Gateway etc.)
    

* * *

## 8\. Appendix: Solution Sketches (spoilers!)

> ⚠️ Pehle khud try karo. Yeh sirf **sketches** hain (exact commands jaisi pichle detailed guide mein thi) — ratta mat maaro, samajh kar likho.

**Appendix A — Office Router**

  * Forwarding: `sudo sysctl -w net.ipv4.ip_forward=1` (persist: `/etc/sysctl.d/99-router.conf`).
  * Namespaces: `ip netns add {pcA,router,pcB}`; veth pairs `ip link add vethA type veth peer name vethA-r`; sire `ip link set vethA netns pcA` etc.
  * IPs: router → `ip addr add 10.10.1.1/24 dev vethA-r` aur `10.10.2.1/24 dev vethB-r`; PCs → `.10` apne subnet mein.
  * Gateways: `ip netns exec pcA ip route add default via 10.10.1.1` (PC-B → .2.1).
  * Static route: `ip route add 10.10.3.0/24 via 10.10.2.2`.
  * Persist: Netplan (Ubuntu) `addresses:` \+ `routes:`; Rocky `nmcli con mod ... +ipv4.routes`.

**Appendix B — NAT (SNAT/DNAT)**

  * `sysctl -w net.ipv4.ip_forward=1`.
  * iptables SNAT: `iptables -t nat -A POSTROUTING -s 10.10.1.0/24 -o eth1 -j MASQUERADE` (fixed IP: `-j SNAT --to-source <ip>`).
  * iptables DNAT: `iptables -t nat -A PREROUTING -i eth1 -p tcp --dport 8080 -j DNAT --to-destination 10.10.1.20:80` \+ `iptables -A FORWARD -p tcp -d 10.10.1.20 --dport 80 -j ACCEPT`.
  * nftables: `nft add table ip nat`; postrouting `... masquerade`; prerouting `... dnat to 10.10.1.20:80`.
  * firewalld: `--add-masquerade`; `--add-forward-port=port=8080:proto=tcp:toport=80:toaddr=10.10.1.20`.
  * Inspect: `conntrack -L`, `iptables -t nat -L -nv`.

**Appendix C — Squid**

  * `/etc/squid/squid.conf`: `http_port 3128`; `acl office_lan src 10.10.1.0/24`; `acl blocked dstdomain .facebook.com .tiktok.com`; `http_access deny blocked`; `http_access allow office_lan`; `http_access deny all`; `cache_dir ufs /var/spool/squid 1000 16 256`.
  * `sudo squid -z` → `systemctl enable --now squid`; firewall open 3128.
  * Verify: `tail -f /var/log/squid/access.log` → TCP_MISS first, TCP_HIT/TCP_MEM_HIT on repeat.

**Appendix D — Firewall + API + Mail**

  * ufw: `default deny incoming` → `allow 22/tcp` → `enable` → `allow 80,5000,25`.
  * API: Flask `app.py` with `/api/health`, `/api/time`; run via `gunicorn --bind 0.0.0.0:5000 app:app`; systemd unit (`ExecStart=`, `Restart=always`, `WantedBy=multi-user.target`) → `enable --now`.
  * Postfix `main.cf`: `myhostname=mail.office.local`, `mydestination=...`, `mynetworks=127.0.0.0/8 10.10.1.0/24`, `inet_interfaces=all`. `enable --now postfix`; open 25; `mail -s test user@localhost`; check `/var/log/mail.log` (or `maillog`).

**Appendix E — Load Balancers**

  * Backends: 2× `python3 -m http.server 8001/8002` with distinct `index.html`.
  * Nginx `upstream pool { server 127.0.0.1:8001; server 127.0.0.1:8002; }` \+ `server{ listen 80; location / { proxy_pass http://pool; } }`; sticky → add `ip_hash;`. Ubuntu: remove default site. `nginx -t` \+ reload.
  * HAProxy `frontend http_in bind *:8080 default_backend web`; `backend web balance roundrobin; option httpchk GET /; server s1 127.0.0.1:8001 check; server s2 ... check`; `listen stats bind *:8404 stats enable stats uri /stats`. `haproxy -c -f ...` \+ `enable --now`.

**Appendix F — API Gateway**

  * Services: `python3 -m http.server 9001/9002`.
  * Nginx: `limit_req_zone $binary_remote_addr zone=apilimit:10m rate=10r/s;`; `upstream users_svc/orders_svc`; locations `/api/users/` → `proxy_pass http://users_svc/;` (with `limit_req zone=apilimit burst=20 nodelay;`), same for orders; `location = /healthz { return 200 "gateway-ok\n"; }`; `location / { return 404 '{"error":"unknown route"}'; }`. `nginx -t` \+ reload; open 8000.



* * *

## 9\. Reference Links

> Offline-likha hai — links verify kar lein.

  * iproute2 / netns — https://man7.org/linux/man-pages/man8/ip-netns.8.html
  * nftables wiki — https://wiki.nftables.org/wiki-nftables/index.php/Main_Page
  * netfilter (iptables) — https://www.netfilter.org/documentation/
  * firewalld — https://firewalld.org/documentation/
  * UFW — https://help.ubuntu.com/community/UFW
  * Squid — http://www.squid-cache.org/Doc/
  * Nginx docs — https://nginx.org/en/docs/
  * Nginx load balancing — https://docs.nginx.com/nginx/admin-guide/load-balancer/http-load-balancer/
  * HAProxy docs — https://docs.haproxy.org/
  * Postfix — https://www.postfix.org/documentation.html
  * Flask — https://flask.palletsprojects.com/ · Gunicorn — https://docs.gunicorn.org/
  * Nginx as API gateway — https://www.nginx.com/blog/deploying-nginx-plus-as-an-api-gateway-part-1/



* * *

_Scenario padho → khud build karo → atko to hint → fir Appendix. Real sikhna keyboard par hota hai, copy-paste se nahi. All the best! 🧠🛠️_
