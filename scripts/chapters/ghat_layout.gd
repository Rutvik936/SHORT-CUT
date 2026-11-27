extends RefCounted
## Spatial source: approved B09.2 Phase A geometry. Coordinates use Godot local X/Z.

const BOUNDS := Rect2i(-56, -1600, 116, 160)
const ARRIVAL := [
	Vector3(-5, 0.00000000, -1440),
	Vector3(-7, 0.25000000, -1448),
	Vector3(-6, 0.85000000, -1455),
	Vector3(-4.49, 1.35000000, -1462),
	Vector3(-4, 1.42127213, -1462),
	Vector3(-4, 1.49327213, -1466),
	Vector3(-2.7, 1.56527213, -1470),
	Vector3(-0.3, 1.61927213, -1473),
	Vector3(0, 1.67327213, -1476),
	Vector3(-0.5, 1.74527213, -1480),
	Vector3(-2.8, 1.81727213, -1484),
	Vector3(-5.5, 2.50000000, -1488),
]
const ROCKY := [
	Vector3(-5.5, 2.50000000, -1488),
	Vector3(2, 3.90000000, -1493),
	Vector3(10, 4.15000000, -1498),
	Vector3(18, 3.45000000, -1505),
	Vector3(24, 3.60000000, -1513),
	Vector3(27, 4.65000000, -1521),
	Vector3(29, 6.10000000, -1531),
	Vector3(24, 7.55000000, -1542),
	Vector3(19, 7.55000000, -1551),
	Vector3(19.7, 6.57000000, -1559),
	Vector3(22.3, 5.92000000, -1563),
	Vector3(26, 5.33007371, -1566),
	Vector3(26, 5.40207371, -1570),
	Vector3(27.3, 5.47407371, -1574),
	Vector3(29.7, 5.52807371, -1577),
	Vector3(30, 5.58207371, -1580),
	Vector3(29.5, 5.65407371, -1584),
	Vector3(27.2, 5.72607371, -1588),
	Vector3(24.5, 5.79807371, -1592),
]
const TIMBER := [
	Vector3(-5.5, 2.50000000, -1488),
	Vector3(-15, 4.30000000, -1492),
	Vector3(-25, 6.85000000, -1501),
	Vector3(-34, 8.00000000, -1517),
	Vector3(-32, 7.45000000, -1526),
	Vector3(-38, 5.95000000, -1533),
	Vector3(-45, 4.88000000, -1540),
	Vector3(-47, 4.65514151, -1547),
	Vector3(-47, 4.72714151, -1551),
	Vector3(-45.7, 4.79914151, -1555),
	Vector3(-43.3, 4.85314151, -1558),
	Vector3(-43, 4.90714151, -1561),
	Vector3(-43.5, 4.97914151, -1565),
	Vector3(-45.8, 5.05114151, -1569),
	Vector3(-48.5, 5.12314151, -1573),
]
const GHAT := [
	Vector3(24, 3.60000000, -1513),
	Vector3(31, 2.65000000, -1508),
	Vector3(36, 1.45000000, -1500),
	Vector3(37.5, 0.60000000, -1491),
	Vector3(36.5, -0.30000000, -1483),
	Vector3(39, -0.15000000, -1476),
	Vector3(44, 0.82000000, -1473),
	Vector3(49, 2.12673474, -1479),
	Vector3(49, 2.19873474, -1483),
	Vector3(50.3, 2.27073474, -1487),
	Vector3(52.7, 2.32473474, -1490),
	Vector3(53, 2.37873474, -1493),
	Vector3(52.5, 2.45073474, -1497),
	Vector3(50.2, 2.52273474, -1501),
	Vector3(47.5, 2.59473474, -1505),
]
const FOOTPATH := [
	Vector3(24, 7.55000000, -1542),
	Vector3(17, 7.75000000, -1546),
	Vector3(9, 8.10000000, -1548),
	Vector3(4, 8.45000000, -1553),
	Vector3(-2, 8.85000000, -1558),
	Vector3(-8, 9.55000000, -1566),
	Vector3(-9.5, 10.30000000, -1572),
	Vector3(-9, 11.15000000, -1578),
]
const ROADS := [ARRIVAL, ROCKY, TIMBER, GHAT, FOOTPATH]
const WIDTHS := [5.2, 5.4, 4.3, 4.5, 2.1]
const SEAM_WIDTH := 4.5
const LANDMARK := Vector2(-4.0, -1489.8)
const JUNCTIONS := [Vector2(-5.5, -1488), Vector2(24, -1513), Vector2(24, -1542)]
const ONWARD := Vector2(-9, -1578)
const PORTS := [Vector3(30, 5.58207371, -1580), Vector3(-43, 4.90714151, -1561), Vector3(53, 2.37873474, -1493), Vector3(0, 1.67327213, -1476)]
const CUT := [Vector2(-4, 14), Vector2(-4, 10), Vector2(-2.7, 6), Vector2(-0.3, 3), Vector2(0, 0), Vector2(-0.5, -4), Vector2(-2.8, -8), Vector2(-5.5, -12)]
const HILLS := [
	[Vector2(-8, -1522), 18, Vector2(14.5, 22.0), -24], # Central hill
	[Vector2(-6, -1509), 6.5, Vector2(9, 10), 27], # Central south shoulder
	[Vector2(1, -1532), 7.0, Vector2(11.7, 9.0), -19], # Central north shoulder
	[Vector2(-45, -1509), 12, Vector2(8.3, 16), 29], # West ridge
	[Vector2(-39, -1540), 7.8, Vector2(5.8, 9.5), -19], # Broken Tree rise
	[Vector2(-45, -1584), 11, Vector2(10, 11), 16], # North-west spur
	[Vector2(-8, -1565), 1.7, Vector2(9, 9), 16], # North saddle shoulder
	[Vector2(-18, -1593), 16, Vector2(12, 13), 31], # Temple ridge
	[Vector2(43, -1566), 12, Vector2(8.2, 15), -25], # Rocky Passage bluff
	[Vector2(46, -1538), 13, Vector2(11, 14), 28], # East ridge
	[Vector2(45, -1492), 10.5, Vector2(3.8, 10.0), -10], # Ghat spur
	[Vector2(-32, -1464), 11.0, Vector2(12.0, 13.0), 24], # South-west spur
	[Vector2(29, -1458), 7.5, Vector2(9, 10.0), 32], # South-east escarpment
]
const GULLIES := [
	[Vector2(-27, -1524), -1.6, Vector2(5.5, 21), -28], # West fold
	[Vector2(-23, -1501), -3.5, Vector2(8.5, 14), -30], # Broken Tree valley apron
	[Vector2(2, -1558), -0.85, Vector2(12, 9), 29], # Northern saddle
	[Vector2(-44, -1538), -2.4, Vector2(5.2, 10), 13], # Broken Tree shelf
	[Vector2(34, -1477), -3.2, Vector2(9.5, 13), 27], # Ghat valley
]
const FORESTS := [
	[Vector2(-34, -1485), Vector2(15, 16), 0],
	[Vector2(18, -1472), Vector2(12, 13), 0],
	[Vector2(1, -1516), Vector2(17, 17), 0],
	[Vector2(-23, -1530), Vector2(11, 13), 0],
	[Vector2(-26, -1553), Vector2(17, 12), 0],
	[Vector2(-38, -1574), Vector2(13, 14), 0],
	[Vector2(6, -1574), Vector2(12, 14), 0],
	[Vector2(46, -1547), Vector2(14, 15), 0],
	[Vector2(53, -1515), Vector2(10, 13), 0],
	[Vector2(46, -1462), Vector2(13, 13), 0],
	[Vector2(50, -1583), Vector2(10, 10), 0],
	[Vector2(-18, -1453), Vector2(11, 10), 0],
]
const OUTCROPS := [
	[Vector2(15, -1521), Vector2(5, 10), -20],
	[Vector2(34, -1558), Vector2(6, 11), 18],
	[Vector2(-35, -1541), Vector2(4, 7), 28],
	[Vector2(46, -1488), Vector2(4, 9), -5],
	[Vector2(-43, -1470), Vector2(5, 9), 21],
	[Vector2(-27, -1592), Vector2(6, 8), 33],
]
const CLEARINGS := [
	[Vector2(-24, -1494), Vector2(4.6, 3.3), 22],
	[Vector2(36, -1512), Vector2(4.0, 3.3), -14],
]
const RELIEF := [
	[Vector2(-17.5, -1491.4), Vector2(5.0, 3.4), 0],
	[Vector2(15.0, -1540.5), Vector2(4.8, 3.4), 0],
]
const EDGE := [Vector2(-14, -1440), Vector2(-20, -1448), Vector2(-36, -1456), Vector2(-47, -1466), Vector2(-42, -1483), Vector2(-51, -1498), Vector2(-49, -1517), Vector2(-55, -1534), Vector2(-52, -1551), Vector2(-53, -1571), Vector2(-44, -1581), Vector2(-36, -1585), Vector2(-30, -1597), Vector2(-12, -1599), Vector2(3, -1591), Vector2(16, -1595), Vector2(29, -1599), Vector2(43, -1593), Vector2(50, -1577), Vector2(45, -1558), Vector2(54, -1547), Vector2(57, -1527), Vector2(54, -1513), Vector2(59, -1498), Vector2(58, -1478), Vector2(53, -1462), Vector2(38, -1453), Vector2(19, -1450), Vector2(11, -1440)]
const TIMBER_MARKER := Vector2(-36, -1534)
const POLE := Vector2(33, -1503)
const BLUFF := Vector2(33, -1558)
const PARKING := Rect2(-2.8, -1467.3, 3.2, 6.6)
