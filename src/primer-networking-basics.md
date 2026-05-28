# Networking Basics — Hinglish Guide

> Yeh document networking ke fundamental concepts ko simple Hinglish (Hindi + English) mein samjhaata hai — taaki padhne mein aasaan ho aur technical terms bhi clear rahein. Har section ke baad questions, lab exercises aur reference links diye gaye hain.

* * *

## Table of Contents

  1. Bridge kya hai?
  2. Switch kya hai?
  3. MAC Addressing
  4. IP Addressing
  5. Subnetting
  6. Do systems ek dusre ko Ping kaise karte hain?
  7. Common Protocols aur unka kaam
     * HTTP Server
     * Mail Server
     * FTP Server
     * NFS Server
     * Database Server (sample)
  8. Questionnaire (Practice Questions)
  9. Lab Exercises
  10. Reference Links



* * *

## 1\. Bridge kya hai?

**Bridge** ek aisa networking device hai jo do ya zyada **network segments** ko jodta (connect karta) hai, taaki woh ek hi network ki tarah behave karein. Bridge OSI model ke **Layer 2 (Data Link Layer)** par kaam karta hai.

### Bridge kaise kaam karta hai?

  * Bridge frames ko **MAC address** ke basis par forward karta hai (IP address ke basis par nahi).
  * Jab koi frame aata hai, bridge dekhta hai ki destination kis segment par hai. Agar destination usi segment par hai jahaan se frame aaya, to bridge use **drop** kar deta hai (forward nahi karta). Isse network traffic kam hota hai — yeh process **filtering** kehlaata hai.
  * Bridge ek **MAC address table** maintain karta hai (learning bridge), jisme woh yaad rakhta hai ki kaunsa device kis port/segment par hai.



### Bridge ke fायde

  * Network ko chote **collision domains** mein todta hai, jisse collisions kam hote hain.
  * Traffic ko local rakhta hai, isse bandwidth efficient use hoti hai.



> **Note:** Aaj-kal pure bridges kam use hote hain — inka kaam ab mostly **switches** karte hain (switch ko aap "multi-port bridge" bhi keh sakte hain).

* * *

## 2\. Switch kya hai?

**Switch** bhi **Layer 2 (Data Link Layer)** device hai, lekin bridge se zyada advanced aur fast hai. Aaj ke LANs (Local Area Networks) mein switch sabse common device hai.

### Switch vs Hub

Feature| Hub| Switch  
---|---|---  
Layer| Layer 1 (Physical)| Layer 2 (Data Link)  
Data forward| Sabhi ports par bhejta hai (broadcast)| Sirf correct port par bhejta hai  
Collision domain| Ek hi (sab share karte hain)| Har port ka apna  
Intelligence| Koi nahi| MAC table maintain karta hai  
  
### Switch kaise kaam karta hai?

  1. **Learning:** Jab frame aata hai, switch source MAC address ko apne **MAC address table (CAM table)** mein note karta hai, saath mein woh kis port se aaya.
  2. **Forwarding:** Destination MAC dekhta hai. Agar destination port table mein hai, to frame sirf usi port par bhejta hai (**unicast**).
  3. **Flooding:** Agar destination MAC table mein nahi mila, to switch use **sabhi ports** par bhejta hai (sirf source port chhod kar).
  4. **Filtering:** Agar source aur destination ek hi port par hain, to frame forward nahi karta.



### Important terms

  * **Full-duplex:** Switch ke har port par device ek saath bhej bhi sakti hai aur receive bhi — koi collision nahi.
  * **VLAN (Virtual LAN):** Ek physical switch ko logically alag-alag networks mein todna.



* * *

## 3\. MAC Addressing

**MAC (Media Access Control) Address** har network interface card (NIC) ko factory mein diya gaya ek **unique physical address** hai. Ise **hardware address** ya **physical address** bhi kehte hain.

### MAC address ka format

  * **48 bits (6 bytes)** ka hota hai, hexadecimal mein likha jaata hai.
  * Example: `00:1A:2B:3C:4D:5E` ya `00-1A-2B-3C-4D-5E`
  * Pehle **3 bytes (OUI — Organizationally Unique Identifier)** manufacturer ko identify karte hain (jaise Intel, Cisco).
  * Aakhri **3 bytes** us specific device ka unique number hota hai.



### Special MAC addresses

  * **Broadcast MAC:** `FF:FF:FF:FF:FF:FF` — yeh frame network ke sabhi devices ko jaata hai.
  * **Unicast:** Ek specific device ko.
  * **Multicast:** Ek group of devices ko.



### MAC vs IP

MAC Address| IP Address  
---|---  
Layer 2 (Data Link)| Layer 3 (Network)  
Physical, NIC mein fixed| Logical, configure ki ja sakti hai  
Local network mein use hota hai| Pure internet par routing ke liye  
Change nahi hota (normally)| Network change hone par badal sakta hai  
  
* * *

## 4\. IP Addressing

**IP (Internet Protocol) Address** ek **logical address** hai jo har device ko network par identify karti hai. Yeh **Layer 3 (Network Layer)** par kaam karti hai aur routing ke liye use hoti hai.

### IPv4

  * **32 bits** ka, 4 octets mein, dot se alag (dotted decimal).
  * Example: `192.168.1.10`
  * Har octet `0` se `255` ke beech.
  * Do parts: **Network portion** \+ **Host portion** (subnet mask decide karta hai konsa kya hai).



### IP Address Classes (IPv4)

Class| Range (1st octet)| Default Subnet Mask| Use  
---|---|---|---  
A| 1 – 126| 255.0.0.0 (/8)| Bahut bade networks  
B| 128 – 191| 255.255.0.0 (/16)| Medium networks  
C| 192 – 223| 255.255.255.0 (/24)| Chote networks  
D| 224 – 239| —| Multicast  
E| 240 – 255| —| Experimental  
  
> `127.x.x.x` **loopback** ke liye reserved hai (`127.0.0.1` = localhost).

### Private IP ranges (RFC 1918)

Yeh internet par directly route nahi hoti, sirf internal networks mein use hoti hain:

  * `10.0.0.0` – `10.255.255.255`
  * `172.16.0.0` – `172.31.255.255`
  * `192.168.0.0` – `192.168.255.255`



### Public vs Private

  * **Private IP:** Ghar/office ke andar ke devices ke liye.
  * **Public IP:** Internet par identify hone ke liye (ISP deta hai).
  * **NAT (Network Address Translation):** Private IP ko public IP mein translate karta hai jab internet access karna ho.



### IPv6 (short intro)

  * **128 bits** ka, hexadecimal, colon se alag.
  * Example: `2001:0db8:85a3::8a2e:0370:7334`
  * IPv4 addresses khatam ho rahe the, isliye IPv6 banaya gaya — bahut bada address space.



* * *

## 5\. Subnetting

**Subnetting** ka matlab hai ek bade network ko chote-chote **subnetworks (subnets)** mein todna. Isse IP addresses ka efficient use hota hai aur network manage karna aasaan hota hai.

### Subnet Mask

Subnet mask batata hai ki IP address ka kitna hissa **network** hai aur kitna **host**.

  * `255.255.255.0` = `/24` → pehle 24 bits network, baaki 8 bits host.
  * **CIDR notation** (`/24`) = kitne bits network ke liye on hain.



### Kuch zaroori formulas

  * **Number of hosts per subnet** = `2^(host bits) − 2` (−2 isliye: ek **network address** , ek **broadcast address** reserve hote hain.)
  * **Number of subnets** = `2^(borrowed bits)`



### Example 1 — /24 network

Network: `192.168.1.0/24`, mask `255.255.255.0`

  * Host bits = 8 → Hosts = `2^8 − 2 = 254`
  * Network address: `192.168.1.0`
  * First usable host: `192.168.1.1`
  * Last usable host: `192.168.1.254`
  * Broadcast address: `192.168.1.255`



### Example 2 — /26 subnetting

Network: `192.168.1.0/26`, mask `255.255.255.192`

  * Host bits = 6 → Hosts per subnet = `2^6 − 2 = 62`
  * Subnet size (block size) = 64 addresses
  * Subnets banenge:



Subnet| Network| Usable Range| Broadcast  
---|---|---|---  
1| 192.168.1.0| .1 – .62| 192.168.1.63  
2| 192.168.1.64| .65 – .126| 192.168.1.127  
3| 192.168.1.128| .129 – .190| 192.168.1.191  
4| 192.168.1.192| .193 – .254| 192.168.1.255  
  
### Quick trick — "Block size"

Block size = `256 − (subnet mask ka relevant octet)`. Jaise `/26` mein last octet `192` hai → block size = `256 − 192 = 64`. Isliye subnets `0, 64, 128, 192` se shuru hote hain.

* * *

## 6\. Do systems ek dusre ko Ping kaise karte hain?

**Ping** ek utility hai jo check karti hai ki do devices ek dusre se network par baat kar paa rahe hain ya nahi. Yeh **ICMP (Internet Control Message Protocol)** use karta hai.

### Command
    
    
    ping 192.168.1.20
    # ya hostname se
    ping google.com
    

### Step-by-step kya hota hai (Same network / LAN)

Maan lo **PC-A (192.168.1.10)** ko **PC-B (192.168.1.20)** ko ping karna hai (dono ek hi subnet par):

  1. PC-A dekhta hai ki destination IP usi subnet mein hai (subnet mask se check karta hai). Haan, same network.
  2. PC-A ko PC-B ka **MAC address** chahiye. Agar nahi pata, to woh **ARP (Address Resolution Protocol)** request bhejta hai: _"192.168.1.20 ka MAC kya hai?"_ — yeh broadcast (`FF:FF:FF:FF:FF:FF`) jaata hai.
  3. PC-B reply karta hai: _"192.168.1.20 ka MAC mera yeh hai"_ (ARP reply, unicast).
  4. Ab PC-A ek **ICMP Echo Request** packet banata hai, usme destination IP = PC-B, destination MAC = PC-B ka MAC. Frame switch ke through PC-B tak jaata hai.
  5. PC-B **ICMP Echo Reply** wapas bhejta hai.
  6. PC-A reply receive karke time (RTT — Round Trip Time) calculate karta hai. Yahi `time=2ms` jaisa output dikhta hai.



### Different network (Router ke through)

Agar destination doosre network par ho (jaise `10.0.0.5`):

  1. PC-A dekhta hai destination alag network par hai → packet **default gateway (router)** ko bhejega.
  2. PC-A ko router (gateway) ka MAC chahiye → ARP karta hai router ke liye.
  3. Packet router ko jaata hai. Router apni routing table dekh kar agla hop decide karta hai aur packet aage forward karta hai (har hop par MAC badalta hai, IP same rehti hai).
  4. Destination tak pahunch kar ICMP reply ulta raasta wapas aata hai.



### Common ping output samajhna
    
    
    Reply from 192.168.1.20: bytes=32 time=1ms TTL=64
    

  * **time** = round trip kitna time laga.
  * **TTL (Time To Live)** = packet kitne hops tak zinda reh sakta hai. Har router ise 1 kam karta hai; 0 hone par packet drop ho jaata hai (infinite loops rokne ke liye).



### Ping fail ho to kya wajah ho sakti hai?

  * Destination device off hai / network par nahi hai.
  * Firewall ICMP block kar raha hai.
  * Galat IP / subnet / gateway configuration.
  * Cable / Wi-Fi connectivity issue.



* * *

## 7\. Common Protocols aur unka kaam

**Protocol** ek set of rules hai jisse devices aapas mein communicate karte hain. Niche client–server model par chalne wale common servers diye gaye hain.

> **TCP vs UDP (jaldi se):** TCP reliable, connection-based (handshake hota hai, data ki guarantee). UDP fast lekin unreliable (no guarantee, jaise video streaming).

### 7.1 HTTP Server

**HTTP (HyperText Transfer Protocol)** web pages serve karne ke liye use hota hai. **HTTPS** iska secure version hai (TLS/SSL encryption ke saath).

  * **Default Port:** HTTP = `80`, HTTPS = `443`
  * **Transport:** TCP
  * **Common software:** Apache, Nginx, Microsoft IIS



**Kaise kaam karta hai:**

  1. Browser (client) server ko ek **HTTP request** bhejta hai (jaise `GET /index.html`).
  2. Server request process karke **HTTP response** bhejta hai — usme status code (jaise `200 OK`, `404 Not Found`) aur content (HTML, image, JSON) hota hai.
  3. Browser content ko render karta hai.



**Common methods:** `GET` (data lena), `POST` (data bhejna), `PUT` (update), `DELETE` (delete).

### 7.2 Mail Server

Email bhejne aur receive karne ke liye alag-alag protocols use hote hain:

Protocol| Kaam| Default Port  
---|---|---  
**SMTP**|  Mail **bhejna** (send)| 25 (587 with auth/TLS)  
**POP3**|  Mail **download** karke server se hatana| 110 (995 secure)  
**IMAP**|  Mail server par rakh kar **sync** karna (multiple devices)| 143 (993 secure)  
  
**Kaise kaam karta hai (simple flow):**

  1. Aap email bhejte hain → aapka mail client **SMTP** se sender's mail server ko deta hai.
  2. Sender's server **SMTP** se receiver ke mail server ko deliver karta hai (DNS ka **MX record** dekh kar).
  3. Receiver apne mail ko **IMAP** ya **POP3** se download/read karta hai.



**Common software:** Postfix, Sendmail, Microsoft Exchange.

### 7.3 FTP Server

**FTP (File Transfer Protocol)** files transfer (upload/download) karne ke liye use hota hai.

  * **Default Ports:** `21` (control/commands), `20` (data transfer in active mode)
  * **Transport:** TCP
  * **Modes:** Active aur Passive (Passive firewall/NAT ke peeche better chalta hai).
  * **Secure versions:** **FTPS** (FTP over SSL/TLS), **SFTP** (SSH File Transfer Protocol — port `22`, alag protocol hai).



**Kaise kaam karta hai:**

  1. Client server se port 21 par connect karke login karta hai (username/password ya anonymous).
  2. Commands control connection par jaate hain (`LIST`, `RETR` download, `STOR` upload).
  3. Actual file data alag data connection par transfer hoti hai.



**Common software:** vsftpd, ProFTPD, FileZilla Server.

### 7.4 NFS Server

**NFS (Network File System)** ek protocol hai jisse aap **remote server ki directory ko apne local system par mount** kar sakte hain — aisa lagega jaise file local hi hai. Yeh mostly **Linux/Unix** environments mein use hota hai.

  * **Default Port:** `2049`
  * **Transport:** TCP / UDP



**Kaise kaam karta hai:**

  1. Server par ek directory **export** ki jaati hai (`/etc/exports` file mein define).
  2. Client us share ko `mount` karta hai: 
         
         mount server_ip:/shared_folder /mnt/local_folder
         

  3. Ab client us folder ko aise use karta hai jaise woh apni hi local disk ho — read/write directly network par hota hai.



**Use case:** Shared storage, centralized files, home directories across many machines.

### 7.5 Database Server (sample)

**Database server** structured data ko store, manage aur queries ke through access dene ke liye hota hai. Client **SQL** (Structured Query Language) bhej kar data maangta/badalta hai.

Database| Default Port| Type  
---|---|---  
MySQL / MariaDB| 3306| Relational (SQL)  
PostgreSQL| 5432| Relational (SQL)  
Microsoft SQL Server| 1433| Relational (SQL)  
MongoDB| 27017| NoSQL (document)  
Redis| 6379| NoSQL (key-value)  
  
**Kaise kaam karta hai (MySQL example):**

  1. Client (app ya tool) database server se connect karta hai (host, port, username, password).
  2. Client ek SQL query bhejta hai: 
         
         SELECT name, email FROM users WHERE city = 'Delhi';
         

  3. Database server query process karta hai, data dhoondta hai, aur **result set** wapas bhejta hai.
  4. Connection band hone tak client aur queries bhej sakta hai.



**Basic SQL operations (CRUD):**
    
    
    -- Create
    INSERT INTO users (name, city) VALUES ('Aman', 'Mumbai');
    -- Read
    SELECT * FROM users;
    -- Update
    UPDATE users SET city = 'Pune' WHERE name = 'Aman';
    -- Delete
    DELETE FROM users WHERE name = 'Aman';
    

* * *

## 8\. Questionnaire (Practice Questions)

### A. Bridge & Switch

  1. Bridge OSI model ke kis layer par kaam karta hai?
  2. Switch aur Hub mein 3 main differences likhiye.
  3. "Flooding" kya hai aur switch ise kab karta hai?
  4. CAM/MAC address table ka kya kaam hai?
  5. Full-duplex aur half-duplex mein kya antar hai?



### B. MAC Addressing

  6. MAC address kitne bits ka hota hai? Iska format example sahit likhiye.
  7. Broadcast MAC address kya hota hai?
  8. OUI ka full form aur kaam batayein.
  9. MAC address aur IP address mein 3 differences likhiye.



### C. IP Addressing

  10. Class A, B, C ke default subnet masks likhiye.
  11. Private IP ranges (RFC 1918) likhiye.
  12. NAT kya hai aur kyun zaroori hai?
  13. `127.0.0.1` ka kya matlab hai?
  14. IPv4 aur IPv6 mein kitne bits ka difference hai?



### D. Subnetting

  15. `/26` subnet mein kitne usable hosts honge?
  16. `255.255.255.0` ko CIDR notation mein likhiye.
  17. Hosts per subnet ka formula kya hai aur `−2` kyun karte hain?
  18. `192.168.10.0/27` ke pehle do subnets aur unke broadcast address nikaaliye.



### E. Ping & Protocols

  19. Ping kis protocol ko use karta hai?
  20. ARP ka kya kaam hai? Ek example dijiye.
  21. TTL kya hota hai aur kyun zaroori hai?
  22. TCP aur UDP mein kya antar hai?
  23. SMTP, POP3, aur IMAP mein kya farak hai?
  24. HTTP ke 4 common methods likhiye.
  25. FTP control aur data connection ke ports kya hain?
  26. NFS ka use case ek line mein samjhaiye.
  27. MySQL aur MongoDB ke default ports kya hain?



* * *

## 9\. Lab Exercises

> Inhe aap apne computer (Linux/Windows) par ya **Cisco Packet Tracer / GNS3 / VirtualBox** jaise virtual lab tools par try kar sakte hain.

### Lab 1 — MAC & IP basics

  * `ipconfig /all` (Windows) ya `ip addr` / `ifconfig` (Linux) chalाiye.
  * Apne system ka **IP address** , **MAC address** , **subnet mask** , aur **default gateway** note kijiye.
  * Pata lagayein ki aapka IP private hai ya public.



### Lab 2 — Ping & ARP

  * Apne gateway ko ping karein: `ping <gateway-ip>`.
  * Ek public site ko ping karein: `ping google.com`.
  * ARP table dekhein: `arp -a`. Note karein kis IP ka kaunsa MAC mila.
  * `tracert google.com` (Windows) ya `traceroute google.com` (Linux) chala kar har hop dekhiye.



### Lab 3 — Subnetting practice

  * Diye gaye network `172.16.0.0/16` ko `/20` subnets mein todiye.
  * Pehle 4 subnets ke network address, usable range, aur broadcast address likhiye.
  * Verify karne ke liye koi online subnet calculator se cross-check karein.



### Lab 4 — Switch simulation (Packet Tracer)

  * 1 switch + 3 PCs ka topology banayein, sabko same subnet ke IP dein.
  * Sabko ek dusre se ping karayein.
  * Switch ki MAC address table dekhein (`show mac address-table`).



### Lab 5 — HTTP Server

  * Python se quick HTTP server chalaiye: 
        
        python3 -m http.server 8080
        

  * Browser mein `http://localhost:8080` kholiye.
  * Browser ke Developer Tools (Network tab) mein request/response headers aur status code dekhiye.



### Lab 6 — Database Server

  * MySQL ya PostgreSQL install karein (ya online sandbox use karein).
  * Ek `users` table banayein aur CRUD operations (INSERT, SELECT, UPDATE, DELETE) practice karein.
  * `SELECT ... WHERE ...` ke saath filtering try karein.



### Lab 7 — FTP / File transfer

  * Ek FTP server (jaise vsftpd / FileZilla Server) setup karein ya public test server use karein.
  * Client se ek file upload aur download karke dekhiye.



### Lab 8 — NFS (Linux)

  * Ek Linux machine par `/srv/share` directory export karein (`/etc/exports`).
  * Doosri machine par use mount karke file create/read karein.



* * *

## 10\. Reference Links

> Niche diye gaye links well-known, reliable sources hain. (Note: yeh document offline banaya gaya, isliye links ko khud verify zaroor karein.)

### General Networking

  * Cisco Networking Basics — https://www.cisco.com/c/en/us/solutions/small-business/resource-center/networking/networking-basics.html
  * Cloudflare Learning Center — https://www.cloudflare.com/learning/
  * GeeksforGeeks Computer Network — https://www.geeksforgeeks.org/computer-network-tutorials/
  * Mozilla MDN — How the web works — https://developer.mozilla.org/en-US/docs/Learn/Getting_started_with_the_web



### Bridge & Switch

  * GeeksforGeeks — Network Devices — https://www.geeksforgeeks.org/network-devices-hub-repeater-bridge-switch-router-gateways/



### MAC & IP Addressing

  * IEEE OUI lookup — https://standards-oui.ieee.org/
  * RFC 1918 (Private IPs) — https://datatracker.ietf.org/doc/html/rfc1918



### Subnetting

  * Subnet Calculator — https://www.subnet-calculator.com/
  * GeeksforGeeks — Subnetting — https://www.geeksforgeeks.org/introduction-to-subnetting/



### Ping / ICMP / ARP

  * RFC 792 (ICMP) — https://datatracker.ietf.org/doc/html/rfc792
  * Cloudflare — What is ICMP — https://www.cloudflare.com/learning/ddos/glossary/internet-control-message-protocol-icmp/



### Protocols (HTTP / Mail / FTP / NFS / DB)

  * MDN HTTP — https://developer.mozilla.org/en-US/docs/Web/HTTP
  * HTTP status codes — https://developer.mozilla.org/en-US/docs/Web/HTTP/Status
  * Apache HTTP Server docs — https://httpd.apache.org/docs/
  * Postfix (mail) — https://www.postfix.org/documentation.html
  * vsftpd (FTP) — https://security.appspot.com/vsftpd.html
  * NFS (Linux) — https://wiki.archlinux.org/title/NFS
  * MySQL docs — https://dev.mysql.com/doc/
  * PostgreSQL docs — https://www.postgresql.org/docs/



### Practice / Labs

  * Cisco Packet Tracer — https://www.netacad.com/courses/packet-tracer
  * GNS3 — https://www.gns3.com/
  * W3Schools SQL — https://www.w3schools.com/sql/



* * *

_Yeh document learning purpose ke liye banaya gaya hai. Networking ke concepts hands-on practice se sabse achhe samajh aate hain — isliye labs zaroor karein. Happy learning! 🙂_
