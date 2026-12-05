local _, atlas = ...
atlas.layers = {
    {"city", "Cities", "INV_Misc_Map_01"},
    {"instance", "Instances", "INV_Misc_Key_03"},
    {"flight", "Flights", "Ability_Mount_Gryphon_01"},
    {"boat", "Boats", "INV_Misc_Fish_10"},
    {"zeppelin", "Zeppelins", "INV_Misc_Toy_07"},
    {"tram", "Tram", "INV_Misc_Gear_01"},
    {"zone", "Zone names", "INV_Misc_Map_01"},
}
atlas.cities = {
    {"Stormwind", 1453, 0.50, 0.53, "Alliance"},
    {"Ironforge", 1455, 0.50, 0.50, "Alliance"},
    {"Darnassus", 1457, 0.50, 0.50, "Alliance"},
    {"Orgrimmar", 1454, 0.50, 0.50, "Horde"},
    {"Thunder Bluff", 1456, 0.50, 0.50, "Horde"},
    {"Undercity", 1458, 0.50, 0.50, "Horde"},
}
atlas.routes = {
    {"boat", {"Menethil Harbor",1437,.050,.632}, {"Theramore",1445,.716,.564}},
    {"boat", {"Menethil Harbor",1437,.047,.572}, {"Auberdine",1439,.325,.431}},
    {"boat", {"Auberdine",1439,.326,.398}, {"Rut'theran Village",1438,.558,.941}},
    {"boat", {"Booty Bay",1434,.257,.733}, {"Ratchet",1413,.638,.388}},
    {"zeppelin", {"Orgrimmar",1411,.507,.137}, {"Grom'gol Base Camp",1434,.315,.295}},
    {"zeppelin", {"Orgrimmar",1411,.507,.137}, {"Undercity",1420,.606,.589}},
    {"zeppelin", {"Undercity",1420,.606,.589}, {"Grom'gol Base Camp",1434,.315,.295}},
    {"tram", {"Stormwind",1453,.632,.082}, {"Ironforge",1455,.767,.512}},
}
