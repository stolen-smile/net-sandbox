Ticket: "Employees can't open intranet.office, and api.office drops half the requests"
Topology: emp (192.168.1.10) → sw-off → edge-fw (192.168.1.1 / 10.0.2.1) → sw-dmz → lb (10.0.2.10 / 10.0.3.1) → sw-back → web1 (10.0.3.10:80) & web2 (10.0.3.11:80).
Symptoms:
1. ping 10.0.2.10 from emp works fine.
2. curl [http://intranet.office](http://intranet.office) fails completely.
3. curl [http://api.office](http://api.office) fails completely at first, and once it gets past the firewall, every second request fails/times out.
Acceptance Criteria
1. emp resolves both intranet.office and api.office to 10.0.2.10.
2. Running for i in 1 2 3 4; do sudo ip netns exec emp curl -s [http://api.office](http://api.office); done alternates cleanly between HELLO_FROM_WEB_1 and HELLO_FROM_WEB_2.
3. intranet.office returns the same alternating responses.
4. edge-fw still only allows TCP 80, TCP 443, and ICMP.
