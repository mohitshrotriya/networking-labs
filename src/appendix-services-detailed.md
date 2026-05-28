# Linux Networking Labs — Hinglish Hands-On Guide

> Yeh lab manual **stock Linux kernel** (Ubuntu 22.04/24.04 ya Rocky Linux 9) par networking scenarios ko hands-on explore karne ke liye hai. Sab kuch standard distro packages aur kernel features (iproute2, nftables/iptables, firewalld/ufw, squid, nginx, haproxy, postfix) se hota hai — koi exotic software nahi.
> 
> Pichle "Networking Basics" document ka continuation hai. Pehle woh concepts samajh lein, phir yahaan implement karein.

* * *

## Table of Contents

  0. Lab Setup & Conventions
  1. Lab A — Office Router (default gateway, static routes, subnets)
  2. Lab B — NAT Router (SNAT & DNAT)
  3. Lab C — Caching Proxy (Squid)
  4. Lab D — Firewall + Port Opening + HTTP/API Server + Mail Server
  5. Lab E — Load Balancers (Nginx & HAProxy)
  6. Lab F — API Gateway (no auth, for now)
  7. Cleanup & Troubleshooting
  8. Reference Links



* * *

## 0\. Lab Setup & Conventions

### Options for running these labs

Aap teen mein se koi bhi approach use kar sakte hain:

  1. **VMs (recommended for beginners):** VirtualBox / KVM / VMware par 3–4 chhoti Ubuntu/Rocky VMs banayein. Har "machine" alag VM.
  2. **Network namespaces (single laptop, fast):** Ek hi Linux machine par `ip netns` se multiple "virtual machines" simulate karein. RAM bachti hai, super fast. (Router lab ke liye especially neat.)
  3. **Containers (LXD/Podman):** Lightweight, lekin networking thoda alag behave karta hai.



> **Tip:** Lab A ka router scenario hum **network namespaces** se bhi dikhayenge taaki ek hi machine par poora topology ban jaaye. Baaki labs single-server par chal jaate hain.

### Distro command differences (cheat sheet)

Kaam| Ubuntu (Debian)| Rocky (RHEL)  
---|---|---  
Package install| `sudo apt install <pkg>`| `sudo dnf install <pkg>`  
Update| `sudo apt update`| `sudo dnf check-update`  
Firewall tool| `ufw` (ya `nftables`)| `firewalld` (default)  
Service control| `systemctl`| `systemctl` (same)  
  
### Conventions used

  * Saare commands `sudo` ke saath (ya root) chalane hain.
  * IP addresses example ke hain — apne lab ke hisaab se badal lein.
  * Har lab ke end mein **Verify** aur (jahaan zaroori) **Persist** steps diye hain.



### Pehle yeh check kar lein
    
    
    ip addr            # interfaces aur IPs
    ip route           # routing table
    cat /proc/sys/net/ipv4/ip_forward   # 0 = forwarding off
    uname -r           # kernel version
    

* * *

## 1\. Lab A — Office Router (default gateway, static routes, subnets)

**Goal:** Ek Linux box ko **router** banana jo do (ya zyada) subnets ke beech traffic forward kare. Internet zaroori nahi — yeh purely internal office routing hai (default gateway, static routes).

### Topology
    
    
       Subnet-1: 10.10.1.0/24                 Subnet-2: 10.10.2.0/24
      +------------+                          +------------+
      |  PC-A      | eth0                eth1 |  PC-B      |
      | 10.10.1.10 |----+              +------| 10.10.2.10 |
      +------------+    |              |      +------------+
                     [ LINUX ROUTER ]
                  eth0: 10.10.1.1
                  eth1: 10.10.2.1
    

PC-A aur PC-B alag subnets par hain. Beech mein Linux router dono ko connect karta hai.

### Approach 1 — Network namespaces (single machine)

Yeh sabse clean tareeka hai poora topology ek laptop par banane ka.
    
    
    # 3 namespaces: pcA, router, pcB
    sudo ip netns add pcA
    sudo ip netns add router
    sudo ip netns add pcB
    
    # veth pairs (virtual cables)
    sudo ip link add vethA type veth peer name vethA-r
    sudo ip link add vethB type veth peer name vethB-r
    
    # PC-A side
    sudo ip link set vethA netns pcA
    sudo ip link set vethA-r netns router
    # PC-B side
    sudo ip link set vethB netns pcB
    sudo ip link set vethB-r netns router
    
    # PC-A interface + IP
    sudo ip netns exec pcA ip addr add 10.10.1.10/24 dev vethA
    sudo ip netns exec pcA ip link set vethA up
    sudo ip netns exec pcA ip link set lo up
    
    # PC-B interface + IP
    sudo ip netns exec pcB ip addr add 10.10.2.10/24 dev vethB
    sudo ip netns exec pcB ip link set vethB up
    sudo ip netns exec pcB ip link set lo up
    
    # Router interfaces (do subnets ke gateway IPs)
    sudo ip netns exec router ip addr add 10.10.1.1/24 dev vethA-r
    sudo ip netns exec router ip addr add 10.10.2.1/24 dev vethB-r
    sudo ip netns exec router ip link set vethA-r up
    sudo ip netns exec router ip link set vethB-r up
    sudo ip netns exec router ip link set lo up
    
    # *** Yeh sabse important step: IP forwarding ON ***
    sudo ip netns exec router sysctl -w net.ipv4.ip_forward=1
    
    # PCs ko default gateway batao (apne subnet ka router IP)
    sudo ip netns exec pcA ip route add default via 10.10.1.1
    sudo ip netns exec pcB ip route add default via 10.10.2.1
    

**Verify:**
    
    
    # PC-A se PC-B ko ping (alag subnet — router ke through jaayega)
    sudo ip netns exec pcA ping -c3 10.10.2.10
    
    # Path dekho
    sudo ip netns exec pcA traceroute 10.10.2.10   # pehla hop 10.10.1.1 (router)
    
    # Router ki routing table
    sudo ip netns exec router ip route
    

Agar ping chal gaya, to congratulations — aapka Linux router kaam kar raha hai! 🎉

### Approach 2 — Real machine / VM ka router

Agar VMs use kar rahe hain (router VM ke 2 NICs `eth0`, `eth1`):
    
    
    # Router VM par interfaces configure
    sudo ip addr add 10.10.1.1/24 dev eth0
    sudo ip addr add 10.10.2.1/24 dev eth1
    sudo ip link set eth0 up
    sudo ip link set eth1 up
    
    # IP forwarding ON (temporary)
    sudo sysctl -w net.ipv4.ip_forward=1
    

PC-A VM par:
    
    
    sudo ip addr add 10.10.1.10/24 dev eth0
    sudo ip route add default via 10.10.1.1
    

PC-B VM par:
    
    
    sudo ip addr add 10.10.2.10/24 dev eth0
    sudo ip route add default via 10.10.2.1
    

### Static routes (extra subnet)

Maan lo ek teesra subnet `10.10.3.0/24` doosre router R2 (`10.10.2.2`) ke peeche hai. Hamare router ko batana padega ki us subnet tak kaise pahunche:
    
    
    # Office router par static route
    sudo ip route add 10.10.3.0/24 via 10.10.2.2 dev eth1
    

Iska matlab: "10.10.3.0/24 ke liye packets 10.10.2.2 ko bhej do." Yahi **static route** hai — manually batana ki kaunsa network kis next-hop se reachable hai.

### Persist (reboot ke baad bhi rahe)

**IP forwarding permanent:**
    
    
    echo 'net.ipv4.ip_forward = 1' | sudo tee /etc/sysctl.d/99-router.conf
    sudo sysctl --system
    

**IP & routes permanent:**

  * **Ubuntu:** Netplan use karein → `/etc/netplan/01-router.yaml`: 
        
        network:
          version: 2
          ethernets:
            eth0:
              addresses: [10.10.1.1/24]
            eth1:
              addresses: [10.10.2.1/24]
              routes:
                - to: 10.10.3.0/24
                  via: 10.10.2.2
        

Phir: `sudo netplan apply`
  * **Rocky:** `nmcli` use karein: 
        
        sudo nmcli con add type ethernet ifname eth0 ipv4.addresses 10.10.1.1/24 ipv4.method manual
        sudo nmcli con mod <con-name> +ipv4.routes "10.10.3.0/24 10.10.2.2"
        




* * *

## 2\. Lab B — NAT Router (SNAT & DNAT)

**Goal:** Office router ko **NAT router** banana. Do cheezein:

  * **SNAT (Source NAT):** Internal private IPs ko ek "public/uplink" IP ke peeche chhupa kar bahar bhejna (jaise ghar ka router karta hai).
  * **DNAT (Destination NAT):** Bahar se aane wale traffic ko internal server par forward karna (**port forwarding**).



> Hum `nftables` (modern) aur `iptables` (classic) dono ke syntax denge. Internal subnet `10.10.1.0/24`, uplink interface `eth1` (jisse "outside" connect hai).

### Pre-requisite
    
    
    sudo sysctl -w net.ipv4.ip_forward=1   # NAT ke liye forwarding ON zaroori
    

### 2.1 SNAT / Masquerade (internal → outside)

**Masquerade** tab use karte hain jab uplink IP dynamic ho (DHCP). Agar fixed public IP ho to `SNAT` use karein.

**Using nftables:**
    
    
    sudo nft add table ip nat
    sudo nft 'add chain ip nat postrouting { type nat hook postrouting priority 100 ; }'
    # Masquerade (dynamic uplink IP)
    sudo nft add rule ip nat postrouting oifname "eth1" ip saddr 10.10.1.0/24 masquerade
    

**Using iptables (classic):**
    
    
    # Masquerade
    sudo iptables -t nat -A POSTROUTING -s 10.10.1.0/24 -o eth1 -j MASQUERADE
    
    # Fixed public IP wala SNAT (agar eth1 ka IP fixed hai, e.g. 203.0.113.5)
    sudo iptables -t nat -A POSTROUTING -s 10.10.1.0/24 -o eth1 -j SNAT --to-source 203.0.113.5
    

**Concept:** SNAT/Masquerade internal client ki source IP ko uplink IP se replace kar deta hai. Reply aane par router yaad rakhta hai (connection tracking) ki yeh reply asal mein kis internal client ka tha, aur use wapas us client ko bhej deta hai.

**Verify:**
    
    
    # Internal client se kuch access karke router par dekho
    sudo conntrack -L            # active NAT translations (conntrack-tools install karein)
    sudo nft list table ip nat   # rules
    sudo iptables -t nat -L -n -v
    

### 2.2 DNAT / Port Forwarding (outside → internal server)

Scenario: Outside se aane wale traffic ko router ke port `8080` par receive karke internal web server `10.10.1.20:80` par bhejna.

**Using nftables:**
    
    
    sudo nft 'add chain ip nat prerouting { type nat hook prerouting priority -100 ; }'
    sudo nft add rule ip nat prerouting iifname "eth1" tcp dport 8080 dnat to 10.10.1.20:80
    # Return traffic ke liye masquerade/snat already upar set hai
    

**Using iptables:**
    
    
    sudo iptables -t nat -A PREROUTING -i eth1 -p tcp --dport 8080 -j DNAT --to-destination 10.10.1.20:80
    # Internal subnet ke liye forward allow + return path NAT
    sudo iptables -A FORWARD -p tcp -d 10.10.1.20 --dport 80 -j ACCEPT
    sudo iptables -t nat -A POSTROUTING -d 10.10.1.20 -p tcp --dport 80 -j MASQUERADE
    

**Concept:** DNAT incoming packet ki **destination** IP/port ko badal kar internal server ki taraf bhej deta hai. Bahar wale ko lagta hai woh router se baat kar raha hai, par actually internal server serve kar raha hai.

**Verify:**
    
    
    # Outside machine se
    curl http://<router-uplink-ip>:8080
    # Router par dekho translation
    sudo conntrack -L | grep 10.10.1.20
    

### Persist NAT rules

  * **iptables:** `sudo apt install iptables-persistent` (Ubuntu) → `sudo netfilter-persistent save`. Rocky par `iptables-services`.
  * **nftables:** `sudo nft list ruleset | sudo tee /etc/nftables.conf` aur `systemctl enable --now nftables`.
  * **firewalld (Rocky default):** masquerade ek command mein: 
        
        sudo firewall-cmd --permanent --zone=public --add-masquerade
        sudo firewall-cmd --permanent --zone=public \
             --add-forward-port=port=8080:proto=tcp:toport=80:toaddr=10.10.1.20
        sudo firewall-cmd --reload
        




* * *

## 3\. Lab C — Caching Proxy (Squid)

**Goal:** **Squid** ek forward proxy + caching server set karna. Clients apne web requests Squid ke through bhejenge; Squid frequently-accessed content cache karke speed badhata hai aur access control deta hai.

### Install
    
    
    # Ubuntu
    sudo apt update && sudo apt install -y squid
    # Rocky
    sudo dnf install -y squid
    

Default config: `/etc/squid/squid.conf`. Default port: **3128**.

### Basic config

Backup le lein, phir edit karein:
    
    
    sudo cp /etc/squid/squid.conf /etc/squid/squid.conf.bak
    sudoedit /etc/squid/squid.conf
    

Yeh lines add/adjust karein (apna LAN subnet daalein):
    
    
    # Listening port
    http_port 3128
    
    # Kaun access kar sakta hai — apna office subnet
    acl office_lan src 10.10.1.0/24
    http_access allow office_lan
    http_access deny all
    
    # Cache directory: ufs <dir> <size-MB> <L1-dirs> <L2-dirs>
    cache_dir ufs /var/spool/squid 1000 16 256
    
    # Memory cache
    cache_mem 256 MB
    
    # Visible hostname
    visible_hostname office-proxy
    

Cache dirs initialize karke service start:
    
    
    sudo squid -z              # cache directories banaye
    sudo systemctl enable --now squid
    sudo systemctl status squid
    

Firewall mein port khole (agar firewall on hai):
    
    
    # Ubuntu (ufw)
    sudo ufw allow 3128/tcp
    # Rocky (firewalld)
    sudo firewall-cmd --permanent --add-port=3128/tcp && sudo firewall-cmd --reload
    

### Client se test

Kisi client machine par proxy point karke test:
    
    
    # Ek baar ke liye env var
    export http_proxy="http://<squid-ip>:3128"
    export https_proxy="http://<squid-ip>:3128"
    curl -v http://example.com
    

### Caching ko verify karna
    
    
    # Access log live dekho — TCP_MISS (pehli baar) vs TCP_HIT/TCP_MEM_HIT (cache se)
    sudo tail -f /var/log/squid/access.log
    

Ek hi page do baar load karein — doosri baar `TCP_HIT` ya `TCP_MEM_HIT` aana chahiye = cache kaam kar raha hai.

### Bonus: kuch sites block karna
    
    
    acl blocked_sites dstdomain .facebook.com .tiktok.com
    http_access deny blocked_sites
    

Reload: `sudo systemctl reload squid`

> **Note (HTTPS):** Modern HTTPS traffic encrypted hota hai, isliye Squid by default uska content cache nahi karta (sirf tunnel karta hai via CONNECT). Deep HTTPS caching ke liye SSL-bump chahiye hota hai jo certificates involve karta hai — lab ke liye HTTP par focus karein.

* * *

## 4\. Lab D — Firewall + Port Opening + HTTP/API Server + Mail Server

**Goal:** Ek server par firewall lagana, sirf zaroori ports kholna, ek **HTTP/API server** chalana, aur ek **mail server** (SMTP) set karna.

### 4.1 Firewall basics

**Ubuntu — ufw:**
    
    
    sudo apt install -y ufw
    sudo ufw default deny incoming
    sudo ufw default allow outgoing
    sudo ufw allow 22/tcp        # SSH (khud ko lock out na karein!)
    sudo ufw enable
    sudo ufw status verbose
    

**Rocky — firewalld:**
    
    
    sudo systemctl enable --now firewalld
    sudo firewall-cmd --get-default-zone        # usually 'public'
    sudo firewall-cmd --permanent --add-service=ssh
    sudo firewall-cmd --reload
    sudo firewall-cmd --list-all
    

> **Zaroori warning:** Remote machine par firewall enable karne se pehle **SSH (port 22) allow** kar lein, warna connection cut ho jaayega.

### 4.2 HTTP / API Server

Hum ek simple API server banayenge. Do options:

**Option A — Nginx (static + reverse proxy):**
    
    
    # Ubuntu
    sudo apt install -y nginx
    # Rocky
    sudo dnf install -y nginx
    sudo systemctl enable --now nginx
    

Test: `curl http://localhost` → Nginx welcome page.

**Option B — Apna API app (Python Flask) + systemd:**
    
    
    sudo apt install -y python3-pip   # ya: sudo dnf install -y python3-pip
    pip3 install flask gunicorn --user
    

App file `/opt/api/app.py`:
    
    
    from flask import Flask, jsonify
    app = Flask(__name__)
    
    @app.get("/api/health")
    def health():
        return jsonify(status="ok", service="office-api")
    
    @app.get("/api/time")
    def now():
        import datetime
        return jsonify(time=datetime.datetime.now().isoformat())
    

Run karke test (dev mode):
    
    
    cd /opt/api
    gunicorn --bind 0.0.0.0:5000 app:app
    # doosre terminal mein
    curl http://localhost:5000/api/health
    

**Port kholna (firewall):**
    
    
    # HTTP (80) aur API (5000)
    sudo ufw allow 80/tcp && sudo ufw allow 5000/tcp                     # Ubuntu
    sudo firewall-cmd --permanent --add-port=80/tcp --add-port=5000/tcp  # Rocky
    sudo firewall-cmd --reload
    

**Production-style — systemd service** (`/etc/systemd/system/office-api.service`):
    
    
    [Unit]
    Description=Office API
    After=network.target
    
    [Service]
    WorkingDirectory=/opt/api
    ExecStart=/usr/bin/gunicorn --bind 0.0.0.0:5000 app:app
    Restart=always
    
    [Install]
    WantedBy=multi-user.target
    
    
    
    sudo systemctl daemon-reload
    sudo systemctl enable --now office-api
    

### 4.3 Mail Server (SMTP with Postfix)

Ek **lab-grade** mail server. (Real internet email ke liye DNS MX records, SPF/DKIM, reverse DNS chahiye — woh production topic hai. Yahaan internal SMTP test karenge.)
    
    
    # Ubuntu (install ke time config wizard aata hai → "Internet Site" choose karein)
    sudo apt install -y postfix mailutils
    # Rocky
    sudo dnf install -y postfix mailx
    

Basic config `/etc/postfix/main.cf` mein verify/set karein:
    
    
    myhostname = mail.office.local
    mydomain = office.local
    myorigin = $mydomain
    inet_interfaces = all
    inet_protocols = ipv4
    mydestination = $myhostname, localhost.$mydomain, localhost, $mydomain
    mynetworks = 127.0.0.0/8 10.10.1.0/24      # apna LAN — relay allow
    

Service start:
    
    
    sudo systemctl enable --now postfix
    sudo systemctl status postfix
    

**Port kholna (SMTP = 25):**
    
    
    sudo ufw allow 25/tcp                                  # Ubuntu
    sudo firewall-cmd --permanent --add-service=smtp       # Rocky
    sudo firewall-cmd --reload
    

**Test (local delivery):**
    
    
    echo "Test body" | mail -s "Hello from lab" user@localhost
    sudo tail -f /var/log/mail.log     # Ubuntu  (Rocky: /var/log/maillog)
    # Mailbox check
    mail        # ya: cat /var/mail/$USER
    

**SMTP conversation manually dekho:**
    
    
    # SMTP handshake live dekhna ho to:
    telnet localhost 25
    # Type karein:
    #   EHLO test.local
    #   MAIL FROM:<a@office.local>
    #   RCPT TO:<user@localhost>
    #   DATA
    #   Subject: Manual test
    #   (blank line) body text .
    #   QUIT
    

> **POP3/IMAP (mail read karna):** Agar clients ko mail download/read karana ho, to **Dovecot** install karein (`sudo apt install dovecot-imapd dovecot-pop3d`). Yeh IMAP(143/993) aur POP3(110/995) serve karta hai. Lab ke liye optional.

* * *

## 5\. Lab E — Load Balancers (Nginx & HAProxy)

**Goal:** Do (ya zyada) backend web servers ke beech traffic distribute karna — taaki ek server par load kam ho aur fault-tolerance mile.

### Setup — 2 backend servers banao

Test ke liye 2 chhote backends (alag IPs ya alag ports). Sabse aasaan:
    
    
    # Backend 1 (port 8001)
    mkdir -p /tmp/s1 && echo "Hello from SERVER 1" > /tmp/s1/index.html
    (cd /tmp/s1 && python3 -m http.server 8001 &)
    
    # Backend 2 (port 8002)
    mkdir -p /tmp/s2 && echo "Hello from SERVER 2" > /tmp/s2/index.html
    (cd /tmp/s2 && python3 -m http.server 8002 &)
    

### 5.1 Nginx as Load Balancer

Install Nginx (upar Lab D mein bataaya). Config `/etc/nginx/conf.d/lb.conf`:
    
    
    upstream backend_pool {
        # Default algorithm: round-robin
        server 127.0.0.1:8001;
        server 127.0.0.1:8002;
    
        # Alternatives:
        # least_conn;                 # sabse kam active connections wale ko
        # ip_hash;                    # same client hamesha same backend (sticky)
        # server 127.0.0.1:8001 weight=3;   # weighted
    }
    
    server {
        listen 80;
        location / {
            proxy_pass http://backend_pool;
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
        }
    }
    

> **Ubuntu note:** default site disable karein taaki port 80 clash na ho: `sudo rm -f /etc/nginx/sites-enabled/default`.
    
    
    sudo nginx -t            # config syntax check
    sudo systemctl reload nginx
    

**Verify (round-robin dikhega):**
    
    
    for i in $(seq 1 6); do curl -s http://localhost/; done
    # Output alternate hoga: SERVER 1, SERVER 2, SERVER 1, ...
    

### 5.2 HAProxy as Load Balancer
    
    
    # Ubuntu
    sudo apt install -y haproxy
    # Rocky
    sudo dnf install -y haproxy
    

Config `/etc/haproxy/haproxy.cfg` (ek frontend + ek backend + stats page):
    
    
    global
        log /dev/log local0
        maxconn 2000
    
    defaults
        mode http
        timeout connect 5s
        timeout client  30s
        timeout server  30s
    
    frontend http_in
        bind *:8080
        default_backend web_servers
    
    backend web_servers
        balance roundrobin
        option httpchk GET /            # health check
        server s1 127.0.0.1:8001 check
        server s2 127.0.0.1:8002 check
    
    # Built-in stats dashboard
    listen stats
        bind *:8404
        stats enable
        stats uri /stats
        stats refresh 5s
    
    
    
    sudo haproxy -c -f /etc/haproxy/haproxy.cfg   # config check
    sudo systemctl enable --now haproxy
    

**Verify:**
    
    
    for i in $(seq 1 6); do curl -s http://localhost:8080/; done   # alternates
    # Stats dashboard browser mein:  http://<server-ip>:8404/stats
    

**Health-check test:** Ek backend band karein (`pkill -f 8002`), phir requests bhejein — HAProxy us dead server ko skip karke sirf zinda backend ko bhejega. Yahi fault-tolerance hai.

**Ports khole:**
    
    
    sudo ufw allow 8080/tcp && sudo ufw allow 8404/tcp                    # Ubuntu
    sudo firewall-cmd --permanent --add-port=8080/tcp --add-port=8404/tcp # Rocky
    sudo firewall-cmd --reload
    

* * *

## 6\. Lab F — API Gateway (no auth, for now)

**Goal:** Ek single entry-point (gateway) banana jo alag-alag URL paths ko alag-alag backend microservices par route kare. Authentication abhi nahi (woh agle stage ka topic — JWT/OAuth/API keys). Hum **Nginx** ko API gateway ki tarah use karenge (path-based routing, rate limiting, header injection).

### Setup — 2 dummy microservices
    
    
    # users-service (port 9001)
    mkdir -p /tmp/users && echo '{"service":"users","data":["alice","bob"]}' > /tmp/users/index.html
    (cd /tmp/users && python3 -m http.server 9001 &)
    
    # orders-service (port 9002)
    mkdir -p /tmp/orders && echo '{"service":"orders","data":[101,102]}' > /tmp/orders/index.html
    (cd /tmp/orders && python3 -m http.server 9002 &)
    

### Gateway config

`/etc/nginx/conf.d/gateway.conf`:
    
    
    # Optional: simple rate limiting (10 requests/sec per IP)
    limit_req_zone $binary_remote_addr zone=apilimit:10m rate=10r/s;
    
    upstream users_svc  { server 127.0.0.1:9001; }
    upstream orders_svc { server 127.0.0.1:9002; }
    
    server {
        listen 8000;
        server_name _;
    
        # Common headers for all routes
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Gateway "office-apigw";
    
        # Route 1: /api/users/*  ->  users service
        location /api/users/ {
            limit_req zone=apilimit burst=20 nodelay;
            proxy_pass http://users_svc/;
        }
    
        # Route 2: /api/orders/* ->  orders service
        location /api/orders/ {
            limit_req zone=apilimit burst=20 nodelay;
            proxy_pass http://orders_svc/;
        }
    
        # Health endpoint of the gateway itself
        location = /healthz {
            return 200 "gateway-ok\n";
            add_header Content-Type text/plain;
        }
    
        # Default: unknown route
        location / {
            return 404 '{"error":"unknown route"}';
            add_header Content-Type application/json;
        }
    }
    
    
    
    sudo nginx -t && sudo systemctl reload nginx
    sudo ufw allow 8000/tcp        # ya firewall-cmd ... 8000/tcp (Rocky)
    

**Verify (path-based routing):**
    
    
    curl -s http://localhost:8000/api/users/     # -> users service JSON
    curl -s http://localhost:8000/api/orders/    # -> orders service JSON
    curl -s http://localhost:8000/healthz        # -> gateway-ok
    curl -s http://localhost:8000/random         # -> 404 unknown route
    

**Rate-limit dekhna:** Tez requests bhejein —
    
    
    for i in $(seq 1 50); do curl -s -o /dev/null -w "%{http_code}\n" http://localhost:8000/api/users/; done
    

Kuch requests `503` (limit exceeded) dikhengi = rate limiting kaam kar raha hai.

> **Aage kya (auth):** Jab auth add karna ho, options hain: Nginx `auth_request` directive ek validation service ko call kare, ya dedicated gateway (Kong, APISIX, Traefik) JWT/API-key validate kare. Abhi gateway "open" hai — concept clear karne ke liye sufficient.

* * *

## 7\. Cleanup & Troubleshooting

### Cleanup (namespaces)
    
    
    sudo ip netns del pcA
    sudo ip netns del pcB
    sudo ip netns del router
    

### Cleanup (background python servers)
    
    
    pkill -f http.server
    

### Reset NAT/firewall rules
    
    
    # iptables flush (careful!)
    sudo iptables -F && sudo iptables -t nat -F
    # nftables flush
    sudo nft flush ruleset
    # ufw reset
    sudo ufw reset
    # firewalld reload to default
    sudo firewall-cmd --reload
    

### Common troubleshooting checklist

Symptom| Check karein  
---|---  
Ping fail across subnets| `ip_forward` ON hai? Router IPs sahi? PCs ka gateway sahi?  
NAT kaam nahi kar raha| `ip_forward` ON? POSTROUTING masquerade rule lagi? `conntrack -L`  
Port forward (DNAT) fail| PREROUTING DNAT rule? FORWARD allow? Internal server suns raha hai?  
Squid block kar raha| `http_access` ACL order? log: `/var/log/squid/access.log`  
Firewall ke baad cut off| SSH (22) allow kiya tha? Console se recover karein  
LB sirf ek backend use kar raha| `nginx -t` / `haproxy -c`, backend up hai? logs dekho  
Service start nahi ho rahi| `systemctl status <svc>`, `journalctl -u <svc> -e`  
  
### Useful inspection commands
    
    
    ss -tlnp                     # kaunse ports par kya sun raha hai
    ip route                     # routing table
    ip -br addr                  # interfaces summary
    sudo nft list ruleset        # all nftables rules
    sudo iptables -t nat -L -nv  # NAT rules
    journalctl -u nginx -e       # service logs
    sudo tcpdump -i any port 80  # live packets dekho
    

* * *

## 8\. Reference Links

> Offline-likha document hai — links khud verify kar lein.

### iproute2 / routing / namespaces

  * iproute2 man pages — https://man7.org/linux/man-pages/man8/ip.8.html
  * Network namespaces tutorial — https://man7.org/linux/man-pages/man8/ip-netns.8.html
  * RHEL networking guide — https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/9/html/configuring_and_managing_networking/index



### NAT / Firewall

  * nftables wiki — https://wiki.nftables.org/wiki-nftables/index.php/Main_Page
  * netfilter (iptables) — https://www.netfilter.org/documentation/
  * firewalld docs — https://firewalld.org/documentation/
  * UFW (Ubuntu) — https://help.ubuntu.com/community/UFW



### Squid

  * Squid official — http://www.squid-cache.org/Doc/
  * Ubuntu Squid guide — https://ubuntu.com/server/docs/proxy-servers-squid



### HTTP / API / Mail

  * Nginx docs — https://nginx.org/en/docs/
  * Gunicorn — https://docs.gunicorn.org/
  * Flask — https://flask.palletsprojects.com/
  * Postfix docs — https://www.postfix.org/documentation.html
  * Dovecot (IMAP/POP3) — https://doc.dovecot.org/



### Load Balancing / API Gateway

  * Nginx load balancing — https://docs.nginx.com/nginx/admin-guide/load-balancer/http-load-balancer/
  * HAProxy docs — https://docs.haproxy.org/
  * Nginx as API gateway — https://www.nginx.com/blog/deploying-nginx-plus-as-an-api-gateway-part-1/



* * *

_Yeh sab labs stock kernel features par chalte hain — koi special hardware nahi chahiye. Har lab ko alag-alag karke samajhein, phir combine karke ek "office network" simulate kar sakte hain: router → NAT → firewall → proxy → load balancer → API gateway. Practice karte raho! 🛠️_
