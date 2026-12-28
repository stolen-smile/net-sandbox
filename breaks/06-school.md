Ticket: "Students can't open the external edu site, and the computer lab is completely offline"
Topology: admin (10.20.1.10), student (10.20.2.10), lab-pc (10.20.3.10), and portal (10.20.10.10, DNS + HTTP) all connect to core-gw ↔ isp ↔ ext-edu (203.0.113.50:80).
Complaints:
1. admin works fine everywhere ([http://portal.school.local](http://portal.school.local) and [http://edu.ext.local](http://edu.ext.local)).
2. student can open [http://portal.school.local](http://portal.school.local), cannot open [http://edu.ext.local](http://edu.ext.local).
3. lab-pc cannot even reach portal (10.20.10.10) or ext-edu (203.0.113.50).
4. (Security policy) student must remain blocked from admin (10.20.1.10).
Acceptance Criteria
1. student curls [http://portal.school.local](http://portal.school.local) and [http://edu.ext.local](http://edu.ext.local).
2. student ping/curl to 10.20.1.10 (admin) still fails/times out.
3. lab-pc curls [http://portal.school.local](http://portal.school.local) and [http://edu.ext.local](http://edu.ext.local).
