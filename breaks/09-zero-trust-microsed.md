Ticket: "Service chain is broken past api, and api -> db isn't hitting fw-auth"
Topology:
frontend (10.0.1.10) → fw-api → api (10.0.2.10:8080) → fw-auth (10.0.2.20 / 10.0.3.1) → auth (10.0.3.10:443) → fw-db (10.0.3.20 / 10.0.4.1) → db (10.0.4.10:5432).
Symptoms:
1. frontend → api works (ping 10.0.2.10 and nc -w 2 10.0.2.10 8080 return OK_API_8080).
2. api → auth (nc -w 2 10.0.3.10 443) times out.
3. auth → db (nc -w 2 10.0.4.10 5432) times out.
4. When api tries to reach db (10.0.4.10:5432), the packet hits the wrong firewall instead of being dropped by fw-auth.
Acceptance Criteria
1. frontend pings 10.0.2.10 and gets OK_API_8080 from 10.0.2.10:8080.
2. api gets OK_AUTH_443 from 10.0.3.10:443.
3. auth gets OK_DB_5432 from 10.0.4.10:5432.
4. api → db (10.0.4.10:5432) is blocked specifically by fw-auth (verify with ip route get 10.0.4.10 inside api and tcpdump on fw-auth).
