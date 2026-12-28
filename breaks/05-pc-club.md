Ticket: "External players can't view our club's live stats server"
Topology: pc1, pc2, and cache (192.168.50.10:80) all connect to sw-lan ↔ gw (192.168.50.1 / 198.51.100.2) ↔ isp ↔ ext-player (203.0.113.20).
Complaints:
1. LAN works fine: pc1 and pc2 can curl [http://cache.club.local](http://cache.club.local) and [http://ext.club.local](http://ext.club.local).
2. External access is broken: When ext-player tries to hit the port-forwarded club stats page at [http://198.51.100.2:8080](http://198.51.100.2:8080), it hangs / times out.
Acceptance Criteria
1. pc1 curls [http://cache.club.local](http://cache.club.local) and [http://ext.club.local](http://ext.club.local).
2. ext-player curls [http://198.51.100.2:8080](http://198.51.100.2:8080) and gets the directory listing from cache.
(Hint for your mental model from earlier: trace the packet through gw in order — PREROUTING (DNAT) happens before FORWARD!)
