Ticket: "Production deploy is partially down — API gateway is reachable, but AI calls fail"
Topology:
• External: user (203.0.113.10) and ext-ai (198.51.100.50:80) connected via isp to edge-fw (192.0.2.2).
• Internal Tiers (all off edge-fw):
• DMZ: api-gw (10.30.1.10:80)
• App: app (10.30.2.10:8080)
• DB: db (10.30.3.10:5432)
• DNS: dns (10.30.4.10:53)
Acceptance Criteria:
1. user → DMZ: user curls [http://192.0.2.2](http://192.0.2.2) and gets api-gw.
2. api-gw → app: api-gw resolves and curls [http://app.prod.local:8080](http://app.prod.local:8080).
3. app → db: app connects to db.prod.local on port 5432 (e.g. nc -w 2 db.prod.local 5432 prints OK_DB_5432).
4. app → ext-ai: app resolves and curls [http://ai.external.local](http://ai.external.local) (and tcpdump on isp shows source IP 192.0.2.2).
5. Security policy: api-gw cannot reach db (10.30.3.10:5432).
