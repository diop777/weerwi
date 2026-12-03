"""
Base administrative hiérarchique complète du Sénégal :
14 Régions -> 46 Départements -> Communes, Quartiers & Villages géolocalisés.

Chaque localité suit le format :
(name, kind, lat, lon)
où kind ∈ {"Capitale", "Chef-lieu", "Commune", "Quartier", "Village", "Cité religieuse"}
"""

SENEGAL_HIERARCHY = [
    {
        "region": "Dakar",
        "departments": [
            {
                "department": "Dakar",
                "localities": [
                    ("Pointe des Almadies", "Quartier", 14.7442, -17.5293),
                    ("Dakar Plateau", "Capitale", 14.6697, -17.4380),
                    ("Parcelles Assainies", "Quartier", 14.7570, -17.4350),
                    ("Médina", "Quartier", 14.6836, -17.4486),
                    ("Yoff", "Quartier", 14.7564, -17.4906),
                    ("Ouakam", "Quartier", 14.7244, -17.4889),
                    ("Ngor", "Quartier", 14.7486, -17.5144),
                    ("Mermoz-Sacré-Cœur", "Quartier", 14.7117, -17.4717),
                    ("Fann-Point E-Amitié", "Quartier", 14.6928, -17.4631),
                    ("Grand Dakar", "Quartier", 14.7031, -17.4542),
                    ("Grand Yoff", "Quartier", 14.7369, -17.4517),
                    ("Fass-Gueule Tapée-Colobane", "Quartier", 14.6889, -17.4533),
                    ("Sicap-Liberté", "Quartier", 14.7167, -17.4589),
                    ("Patte d'Oie", "Quartier", 14.7478, -17.4439),
                    ("Cambérène", "Cité religieuse", 14.7675, -17.4203),
                    ("Hann Bel-Air", "Quartier", 14.7239, -17.4314),
                    ("HLM", "Quartier", 14.7089, -17.4461),
                    ("Biscuiterie", "Quartier", 14.7069, -17.4508),
                    ("Gorée", "Commune", 14.6669, -17.3983),
                ],
            },
            {
                "department": "Pikine",
                "localities": [
                    ("Pikine Ouest", "Quartier", 14.7546, -17.3989),
                    ("Pikine Nord", "Quartier", 14.7631, -17.3919),
                    ("Pikine Est", "Quartier", 14.7556, -17.3822),
                    ("Thiaroye-sur-Mer", "Quartier", 14.7422, -17.3811),
                    ("Thiaroye Gare", "Quartier", 14.7514, -17.3672),
                    ("Diamaguène Sicap Mbao", "Quartier", 14.7564, -17.3458),
                    ("Mbao", "Commune", 14.7347, -17.3264),
                    ("Guinaw Rail", "Quartier", 14.7519, -17.4050),
                    ("Dalifort", "Quartier", 14.7358, -17.4106),
                ],
            },
            {
                "department": "Guédiawaye",
                "localities": [
                    ("Golf Sud", "Quartier", 14.7736, -17.4067),
                    ("Sam Notaire", "Quartier", 14.7761, -17.3964),
                    ("Ndiarème Limamoulaye", "Quartier", 14.7789, -17.3867),
                    ("Wakhinane Nimzatt", "Quartier", 14.7775, -17.3767),
                    ("Médina Gounass", "Quartier", 14.7678, -17.3819),
                ],
            },
            {
                "department": "Keur Massar",
                "localities": [
                    ("Keur Massar Nord", "Commune", 14.7833, -17.3167),
                    ("Keur Massar Sud", "Commune", 14.7667, -17.3125),
                    ("Yeumbeul Nord", "Quartier", 14.7742, -17.3506),
                    ("Yeumbeul Sud", "Quartier", 14.7658, -17.3561),
                    ("Malika", "Commune", 14.7917, -17.3333),
                    ("Jaxaay-Parcelles", "Quartier", 14.7611, -17.2917),
                ],
            },
            {
                "department": "Rufisque",
                "localities": [
                    ("Rufisque Ouest", "Commune", 14.7153, -17.2733),
                    ("Rufisque Nord", "Commune", 14.7250, -17.2667),
                    ("Bargny", "Commune", 14.6961, -17.2300),
                    ("Diamniadio", "Commune", 14.7250, -17.1833),
                    ("Sangalkam", "Commune", 14.7833, -17.2333),
                    ("Sébikotane", "Commune", 14.7467, -17.1367),
                    ("Yène", "Village", 14.6333, -17.1667),
                    ("Sendou", "Village", 14.6750, -17.2050),
                ],
            },
        ],
    },
    {
        "region": "Thiès",
        "departments": [
            {
                "department": "Thiès",
                "localities": [
                    ("Thiès Nord", "Chef-lieu", 14.7950, -16.9260),
                    ("Thiès Ouest", "Quartier", 14.7860, -16.9380),
                    ("Thiès Est", "Quartier", 14.7886, -16.9120),
                    ("Khombole", "Commune", 14.7667, -16.7000),
                    ("Pout", "Commune", 14.7711, -17.0617),
                    ("Kayar", "Commune", 14.9167, -17.1167),
                    ("Fandène", "Village", 14.8167, -16.8667),
                    ("Notto", "Village", 14.6833, -16.9667),
                    ("Tassette", "Village", 14.6333, -16.9333),
                    ("Touba Toul", "Village", 14.8167, -16.6500),
                ],
            },
            {
                "department": "Tivaouane",
                "localities": [
                    ("Tivaouane", "Cité religieuse", 14.9514, -16.8189),
                    ("Ndiassane", "Cité religieuse", 14.8350, -16.8450),
                    ("Mboro", "Commune", 15.1389, -16.8833),
                    ("Mékhé", "Commune", 15.1100, -16.6250),
                    ("Pire Goureye", "Village", 15.0000, -16.7000),
                    ("Niakhène", "Village", 15.0500, -16.4833),
                    ("Mérina Dakhar", "Village", 15.1000, -16.5333),
                    ("Notto Gouye Diama", "Village", 15.0500, -16.9500),
                    ("Taïba Ndiaye", "Village", 15.0500, -16.8833),
                ],
            },
            {
                "department": "Mbour",
                "localities": [
                    ("Mbour", "Commune", 14.4167, -16.9667),
                    ("Saly Portudal", "Quartier", 14.4450, -17.0150),
                    ("Ngaparou", "Commune", 14.4667, -17.0667),
                    ("Somone", "Commune", 14.4833, -17.0833),
                    ("Popenguine-Ndayane", "Commune", 14.5500, -17.1167),
                    ("Joal-Fadiouth", "Commune", 14.1667, -16.8333),
                    ("Nguékhokh", "Commune", 14.5167, -17.0000),
                    ("Thiadiaye", "Commune", 14.4167, -16.7000),
                    ("Ndiass", "Village", 14.6667, -17.0833),
                    ("Malicounda", "Village", 14.4667, -16.9333),
                    ("Sindia", "Village", 14.5667, -17.0167),
                    ("Fissel", "Village", 14.5167, -16.6167),
                ],
            },
        ],
    },
    {
        "region": "Diourbel",
        "departments": [
            {
                "department": "Mbacké",
                "localities": [
                    ("Touba Mosquée", "Cité religieuse", 14.8647, -15.8756),
                    ("Touba Darou Khoudoss", "Quartier", 14.8720, -15.8690),
                    ("Touba Ndamatou", "Quartier", 14.8550, -15.8820),
                    ("Mbacké", "Commune", 14.7903, -15.9086),
                    ("Taïf", "Village", 14.6333, -15.9500),
                    ("Kael", "Village", 14.7000, -16.0167),
                    ("Sadio", "Village", 14.7167, -15.6500),
                    ("Missirah", "Village", 14.7833, -15.9833),
                    ("Dalla Ngabou", "Village", 14.8833, -15.7833),
                ],
            },
            {
                "department": "Diourbel",
                "localities": [
                    ("Diourbel", "Chef-lieu", 14.6550, -16.2314),
                    ("Ndoulo", "Village", 14.7333, -16.1667),
                    ("Ndindy", "Village", 14.7833, -16.2167),
                    ("Tocky Gare", "Village", 14.6000, -16.1333),
                    ("Gade Escale", "Village", 14.6167, -16.3000),
                ],
            },
            {
                "department": "Bambey",
                "localities": [
                    ("Bambey", "Commune", 14.6989, -16.4533),
                    ("Baba Garage", "Village", 14.8167, -16.5167),
                    ("Lambaye", "Village", 14.7833, -16.4167),
                    ("Ngoye", "Village", 14.6167, -16.4333),
                    ("Réfane", "Village", 14.5667, -16.4500),
                    ("Dangalma", "Village", 14.7000, -16.5333),
                ],
            },
        ],
    },
    {
        "region": "Saint-Louis",
        "departments": [
            {
                "department": "Saint-Louis",
                "localities": [
                    ("Saint-Louis (Île Ndar)", "Chef-lieu", 16.0246, -16.5042),
                    ("Guet Ndar", "Quartier", 16.0260, -16.5110),
                    ("Sor", "Quartier", 16.0179, -16.4896),
                    ("Mpal", "Commune", 15.9333, -16.2500),
                    ("Gandon", "Village", 15.9667, -16.4333),
                    ("Fass Ngom", "Village", 15.9000, -16.3500),
                    ("Ndiébène Gandiol", "Village", 15.8833, -16.5000),
                ],
            },
            {
                "department": "Dagana",
                "localities": [
                    ("Richard-Toll", "Commune", 16.4625, -15.7008),
                    ("Dagana", "Commune", 16.5167, -15.5000),
                    ("Ross Béthio", "Commune", 16.2667, -16.1333),
                    ("Rosso Sénégal", "Commune", 16.5000, -15.8000),
                    ("Gaé", "Commune", 16.5167, -15.6333),
                    ("Mbane", "Village", 16.2667, -15.8000),
                    ("Ronkh", "Village", 16.4167, -16.0833),
                    ("Diama", "Village", 16.2167, -16.4167),
                ],
            },
            {
                "department": "Podor",
                "localities": [
                    ("Podor", "Commune", 16.6528, -14.9589),
                    ("Ndioum", "Commune", 16.5131, -14.6467),
                    ("Golléré", "Commune", 16.2333, -14.1333),
                    ("Aéré Lao", "Commune", 16.3667, -14.3167),
                    ("Pété", "Commune", 16.3333, -14.2333),
                    ("Saldé", "Village", 16.1667, -13.9000),
                    ("Mboumba", "Village", 16.4333, -14.4500),
                    ("Gamadji Saré", "Village", 16.5667, -14.7833),
                    ("Guédé Village", "Village", 16.5500, -14.7667),
                    ("Cascas", "Village", 16.3833, -14.0833),
                ],
            },
        ],
    },
    {
        "region": "Louga",
        "departments": [
            {
                "department": "Louga",
                "localities": [
                    ("Louga", "Chef-lieu", 15.6186, -16.2244),
                    ("Keur Serigne Louga", "Quartier", 15.6220, -16.2180),
                    ("Sakal", "Village", 15.7333, -16.2667),
                    ("Léona", "Village", 15.7167, -16.4333),
                    ("Coki", "Village", 15.5000, -15.9833),
                    ("Ndiagne", "Village", 15.5667, -16.0667),
                    ("Keur Momar Sarr", "Village", 15.9167, -15.9667),
                    ("Nguène Sarr", "Village", 15.6667, -16.1500),
                    ("Mbédiène", "Village", 15.7667, -16.1833),
                    ("Potou", "Village", 15.7500, -16.4833),
                ],
            },
            {
                "department": "Kébémer",
                "localities": [
                    ("Kébémer", "Commune", 15.3667, -16.4333),
                    ("Guéoul", "Commune", 15.4833, -16.3500),
                    ("Ndande", "Village", 15.2667, -16.4833),
                    ("Darou Mousty", "Cité religieuse", 15.0417, -16.0417),
                    ("Sagatta Gueth", "Village", 15.3167, -16.1333),
                    ("Lompoul", "Village", 15.4500, -16.7000),
                    ("Thieppe", "Village", 15.4000, -16.5833),
                    ("Touba Mérina", "Village", 15.1667, -16.1667),
                ],
            },
            {
                "department": "Linguère",
                "localities": [
                    ("Linguère", "Commune", 15.3953, -15.1192),
                    ("Dahra Djolof", "Commune", 15.3483, -15.4792),
                    ("Mbeuleukhé", "Commune", 15.5167, -15.2333),
                    ("Yang-Yang", "Village", 15.5833, -15.3333),
                    ("Dodji", "Village", 15.5333, -14.9667),
                    ("Barkédji", "Village", 15.2833, -14.8667),
                    ("Boulal", "Village", 15.2500, -15.6500),
                    ("Dealy", "Village", 15.1500, -15.5833),
                    ("Labgar", "Village", 15.8333, -14.8167),
                    ("Thiel", "Village", 14.8500, -15.0667),
                ],
            },
        ],
    },
    {
        "region": "Kaolack",
        "departments": [
            {
                "department": "Kaolack",
                "localities": [
                    ("Kaolack (Médina Baye)", "Cité religieuse", 14.1520, -16.0726),
                    ("Léona Niassène", "Cité religieuse", 14.1450, -16.0660),
                    ("Kahone", "Commune", 14.1500, -16.0333),
                    ("Gandiaye", "Commune", 14.2333, -16.2667),
                    ("Ndoffane", "Commune", 13.9167, -15.9333),
                    ("Sibassor", "Commune", 14.1833, -16.1667),
                    ("Ndiedieng", "Village", 14.0500, -15.9667),
                    ("Latmingué", "Village", 14.0000, -16.0667),
                    ("Keur Socé", "Village", 14.0333, -16.1167),
                ],
            },
            {
                "department": "Nioro du Rip",
                "localities": [
                    ("Nioro du Rip", "Commune", 13.7500, -15.7833),
                    ("Keur Madiabel", "Commune", 13.8500, -16.0500),
                    ("Médina Sabakh", "Village", 13.6000, -15.6000),
                    ("Paoskoto", "Village", 13.7833, -15.8167),
                    ("Wack Ngouna", "Village", 13.7667, -16.0000),
                    ("Taïba Niassène", "Village", 13.7000, -15.8833),
                ],
            },
            {
                "department": "Guinguinéo",
                "localities": [
                    ("Guinguinéo", "Commune", 14.2667, -15.9500),
                    ("Mboss", "Commune", 14.2667, -15.8667),
                    ("Fass", "Commune", 14.2167, -15.9000),
                    ("Nguélou", "Village", 14.3167, -15.9667),
                    ("Khelcom Birane", "Village", 14.3333, -15.8500),
                ],
            },
        ],
    },
    {
        "region": "Fatick",
        "departments": [
            {
                "department": "Fatick",
                "localities": [
                    ("Fatick", "Chef-lieu", 14.3390, -16.4111),
                    ("Diofior", "Commune", 14.1833, -16.6667),
                    ("Niakhar", "Village", 14.4833, -16.4000),
                    ("Fimela", "Village", 14.1333, -16.6833),
                    ("Palmarin", "Village", 14.0167, -16.7667),
                    ("Tattaguine", "Village", 14.4333, -16.5833),
                    ("Diakhao", "Village", 14.3833, -16.2667),
                ],
            },
            {
                "department": "Foundiougne",
                "localities": [
                    ("Foundiougne", "Commune", 14.1333, -16.4667),
                    ("Sokone", "Commune", 13.8833, -16.3667),
                    ("Passy", "Commune", 13.9833, -16.2667),
                    ("Karang Poste", "Commune", 13.6000, -16.4167),
                    ("Toubacouta", "Village", 13.7833, -16.4833),
                    ("Dionewar", "Village", 13.8833, -16.7333),
                    ("Niodior", "Village", 13.8667, -16.7167),
                    ("Djilor", "Village", 14.0667, -16.3333),
                ],
            },
            {
                "department": "Gossas",
                "localities": [
                    ("Gossas", "Commune", 14.4833, -16.0667),
                    ("Colobane", "Village", 14.5500, -15.8667),
                    ("Ouadiour", "Village", 14.4167, -16.0500),
                    ("Mbar", "Village", 14.5500, -15.7667),
                ],
            },
        ],
    },
    {
        "region": "Kaffrine",
        "departments": [
            {
                "department": "Kaffrine",
                "localities": [
                    ("Kaffrine", "Chef-lieu", 14.1059, -15.5508),
                    ("Nganda", "Commune", 13.8333, -15.4167),
                    ("Gniby", "Village", 14.2333, -15.6500),
                    ("Kahi", "Village", 14.1500, -15.4833),
                    ("Kathiotte", "Village", 13.9500, -15.4500),
                ],
            },
            {
                "department": "Birkelane",
                "localities": [
                    ("Birkelane", "Commune", 14.1333, -15.7500),
                    ("Mabo", "Village", 14.0667, -15.8333),
                    ("Keur Mboucki", "Village", 14.2167, -15.7500),
                ],
            },
            {
                "department": "Koungheul",
                "localities": [
                    ("Koungheul", "Commune", 13.9833, -14.8000),
                    ("Missirah Wadène", "Village", 14.1333, -14.9500),
                    ("Ida Mouride", "Village", 13.9667, -14.6667),
                    ("Lour Escale", "Village", 13.9500, -14.4833),
                ],
            },
            {
                "department": "Malem-Hodar",
                "localities": [
                    ("Malem-Hodar", "Commune", 14.0886, -15.2914),
                    ("Darou Minam", "Village", 14.2333, -15.3000),
                    ("Ndioum Ngainth", "Village", 14.1500, -15.2000),
                ],
            },
        ],
    },
    {
        "region": "Matam",
        "departments": [
            {
                "department": "Matam",
                "localities": [
                    ("Matam", "Chef-lieu", 15.6559, -13.2554),
                    ("Ourossogui", "Commune", 15.6058, -13.3214),
                    ("Thilogne", "Commune", 15.9333, -13.6667),
                    ("Nguidjilone", "Commune", 15.8167, -13.4500),
                    ("Agnam Civol", "Village", 16.0000, -13.6833),
                    ("Ogo", "Village", 15.5667, -13.3000),
                    ("Bokidiawé", "Village", 15.7333, -13.3667),
                ],
            },
            {
                "department": "Kanel",
                "localities": [
                    ("Kanel", "Commune", 15.4917, -13.1764),
                    ("Semmé", "Commune", 15.1833, -12.9333),
                    ("Waoundé", "Commune", 15.2667, -12.8667),
                    ("Dembancané", "Commune", 15.2667, -12.9833),
                    ("Hamady Ounaré", "Commune", 15.3167, -13.0667),
                    ("Sinthiou Bamambé", "Commune", 15.4500, -13.1500),
                    ("Orkadiéré", "Village", 15.3667, -13.0500),
                ],
            },
            {
                "department": "Ranérou",
                "localities": [
                    ("Ranérou", "Commune", 15.3000, -13.9667),
                    ("Vélingara Ferlo", "Village", 15.0500, -14.3167),
                    ("Lougré Thioly", "Village", 15.4167, -14.3500),
                    ("Oudalaye", "Village", 15.1833, -13.7333),
                ],
            },
        ],
    },
    {
        "region": "Tambacounda",
        "departments": [
            {
                "department": "Tambacounda",
                "localities": [
                    ("Tambacounda", "Chef-lieu", 13.7707, -13.6673),
                    ("Makacoulibantang", "Village", 13.5333, -14.0167),
                    ("Koussanar", "Village", 13.8667, -14.0833),
                    ("Missirah", "Village", 13.5500, -13.5167),
                    ("Dialacoto", "Village", 13.3167, -13.2833),
                    ("Sinthiou Malème", "Village", 13.8167, -13.9167),
                ],
            },
            {
                "department": "Bakel",
                "localities": [
                    ("Bakel", "Commune", 14.9019, -12.4583),
                    ("Diawara", "Commune", 15.0167, -12.5333),
                    ("Kidira", "Commune", 14.4567, -12.2144),
                    ("Moudéry", "Village", 15.0000, -12.5833),
                    ("Gathiary", "Village", 14.6667, -12.4000),
                ],
            },
            {
                "department": "Goudiry",
                "localities": [
                    ("Goudiry", "Commune", 14.1833, -12.7167),
                    ("Kothiary", "Commune", 13.9667, -13.3500),
                    ("Bala", "Village", 14.0167, -13.1500),
                    ("Dianké Makha", "Village", 14.3333, -12.8333),
                ],
            },
            {
                "department": "Koumpentoum",
                "localities": [
                    ("Koumpentoum", "Commune", 13.9833, -14.5500),
                    ("Malème Niani", "Commune", 13.9667, -14.3000),
                    ("Kouthiaba Wolof", "Village", 14.2333, -14.5500),
                    ("Payar", "Village", 14.2833, -14.7000),
                ],
            },
        ],
    },
    {
        "region": "Kédougou",
        "departments": [
            {
                "department": "Kédougou",
                "localities": [
                    ("Kédougou", "Chef-lieu", 12.5579, -12.1743),
                    ("Bandafassi", "Village", 12.5333, -12.3167),
                    ("Dindéfélo", "Village", 12.3667, -12.3167),
                    ("Fongolimbi", "Village", 12.4167, -12.0167),
                    ("Tomboronkoto", "Village", 12.7833, -12.3000),
                ],
            },
            {
                "department": "Saraya",
                "localities": [
                    ("Saraya", "Commune", 12.8322, -11.7539),
                    ("Sabodala", "Village", 13.1833, -12.1167),
                    ("Khossanto", "Village", 13.0667, -12.0167),
                    ("Bembou", "Village", 12.8833, -11.8333),
                ],
            },
            {
                "department": "Salémata",
                "localities": [
                    ("Salémata", "Commune", 12.6300, -12.8150),
                    ("Dakatéli", "Village", 12.5500, -12.7167),
                    ("Ethiolo", "Village", 12.5667, -12.8833),
                    ("Oubadji", "Village", 12.4833, -12.9000),
                ],
            },
        ],
    },
    {
        "region": "Kolda",
        "departments": [
            {
                "department": "Kolda",
                "localities": [
                    ("Kolda", "Chef-lieu", 12.8939, -14.9412),
                    ("Dabo", "Commune", 12.8167, -14.5000),
                    ("Salikégné", "Commune", 12.6667, -14.8833),
                    ("Saré Yoba Diéga", "Commune", 12.9333, -14.8167),
                    ("Dioulacolon", "Village", 12.8167, -14.9833),
                    ("Médina El Hadji", "Village", 12.9833, -14.7000),
                ],
            },
            {
                "department": "Vélingara",
                "localities": [
                    ("Vélingara", "Commune", 13.1500, -14.1167),
                    ("Kounkané", "Commune", 12.9333, -14.0833),
                    ("Diaobé-Kabendou", "Commune", 13.0500, -14.0167),
                    ("Médina Gounass (Casamance)", "Cité religieuse", 13.1333, -13.7667),
                    ("Bonconto", "Village", 13.0167, -14.1833),
                    ("Linkéring", "Village", 13.2167, -13.9500),
                ],
            },
            {
                "department": "Médina Yoro Foulah",
                "localities": [
                    ("Médina Yoro Foulah", "Commune", 13.3100, -14.7167),
                    ("Pata", "Commune", 13.3500, -15.0500),
                    ("Fafacourou", "Village", 13.1167, -14.8667),
                    ("Ndorna", "Village", 13.2167, -14.7833),
                ],
            },
        ],
    },
    {
        "region": "Sédhiou",
        "departments": [
            {
                "department": "Sédhiou",
                "localities": [
                    ("Sédhiou", "Chef-lieu", 12.7081, -15.5569),
                    ("Marsassoum", "Commune", 12.8275, -15.9806),
                    ("Diannah Malary", "Commune", 12.7667, -15.6500),
                    ("Diendé", "Village", 12.7667, -15.5833),
                    ("Sakar", "Village", 12.6667, -15.4667),
                ],
            },
            {
                "department": "Bounkiling",
                "localities": [
                    ("Bounkiling", "Commune", 13.0375, -15.6964),
                    ("Madina Wandifa", "Commune", 12.9333, -15.7667),
                    ("Diaroumé", "Village", 13.0500, -15.5667),
                    ("Bona", "Village", 12.9167, -15.9000),
                    ("Tankon", "Village", 13.1833, -15.5500),
                ],
            },
            {
                "department": "Goudomp",
                "localities": [
                    ("Goudomp", "Commune", 12.5778, -15.8722),
                    ("Samine", "Commune", 12.5167, -15.6667),
                    ("Tanaff", "Commune", 12.5167, -15.3500),
                    ("Diattacounda", "Commune", 12.5500, -15.6667),
                    ("Simbandi Brassou", "Village", 12.5667, -15.7500),
                ],
            },
        ],
    },
    {
        "region": "Ziguinchor",
        "departments": [
            {
                "department": "Ziguinchor",
                "localities": [
                    ("Ziguinchor", "Chef-lieu", 12.5681, -16.2719),
                    ("Boucotte", "Quartier", 12.5720, -16.2780),
                    ("Néma", "Quartier", 12.5550, -16.2650),
                    ("Niaguis", "Village", 12.5500, -16.1667),
                    ("Adéane", "Village", 12.6333, -16.0167),
                    ("Boutoupa-Camaracounda", "Village", 12.4667, -16.2167),
                    ("Enampore", "Village", 12.5167, -16.4333),
                ],
            },
            {
                "department": "Bignona",
                "localities": [
                    ("Bignona", "Commune", 12.8103, -16.2264),
                    ("Thionck-Essyl", "Commune", 12.7833, -16.5167),
                    ("Diouloulou", "Commune", 13.0667, -16.5833),
                    ("Kafountine", "Village", 12.9333, -16.7500),
                    ("Abéné", "Village", 13.0000, -16.7333),
                    ("Sindian", "Village", 12.9667, -16.1833),
                    ("Tendouck", "Village", 12.7167, -16.4500),
                    ("Suelle", "Village", 12.8833, -16.3333),
                    ("Kartiack", "Village", 12.8167, -16.4333),
                ],
            },
            {
                "department": "Oussouye",
                "localities": [
                    ("Cap Skirring", "Commune", 12.3894, -16.7422),
                    ("Oussouye", "Commune", 12.4850, -16.5469),
                    ("Diembéring", "Village", 12.4667, -16.7833),
                    ("Kabrousse", "Village", 12.3500, -16.7167),
                    ("Mlomp", "Village", 12.5500, -16.5833),
                    ("Elinkine", "Village", 12.5167, -16.6500),
                    ("Carabane", "Village", 12.5500, -16.7000),
                    ("Santhiaba Manjaque", "Village", 12.3833, -16.6167),
                ],
            },
        ],
    },
]


def build_senegal_regions_flat() -> list[dict]:
    """Construit la structure 'regions' enrichie (avec champ 'department' sur chaque localité) pour COUNTRIES_CATALOG['SN']."""
    out = []
    for reg in SENEGAL_HIERARCHY:
        locs = []
        for dep in reg["departments"]:
            for (name, kind, lat, lon) in dep["localities"]:
                locs.append({
                    "name": name,
                    "type": kind,
                    "department": dep["department"],
                    "lat": lat,
                    "lon": lon,
                })
        out.append({
            "region": reg["region"],
            "departments": [d["department"] for d in reg["departments"]],
            "localities": locs,
        })
    return out
