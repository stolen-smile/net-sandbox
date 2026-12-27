Ticket: *Office network is broken after Friday maintenance*
Topology (known): staff ↔ sw-staff ↔ router (also connected to guest, intranet, and isp ↔ ext-web).
Complaints:
## Staff can pull a DHCP lease, cannot open the internal site [http://intranet.office.local](http://intranet.office.local), and cannot reach the external site [http://site.ext.local](http://site.ext.local).
## Guest Wi-Fi cannot reach the external site [http://203.0.113.10](http://203.0.113.10) either.
3. (Security policy) Guest must stay blocked from intranet (10.10.30.10) and staff (10.10.10.0/24).
### Acceptance Criteria
1. staff gets a 10.10.10.x lease, resolves and curls [http://intranet.office.local](http://intranet.office.local).
2. staff curls [http://site.ext.local](http://site.ext.local) (and tcpdump on isp shows source IP **198**.51.**100**.2).
3. guest curls [http://**203**.0.**113**.10](http://**203**.0.**113**.10), and curl --max-time 2 [http://10.10.30.10](http://10.10.30.10) times out/fails.