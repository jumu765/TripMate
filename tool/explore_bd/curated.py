# Curated Explore Bangladesh content.
#
# Everything in this file is TripMate editorial guidance. It is published
# with verification_status 'unverified' and shown to users as general
# guidance to check locally. Sourced facts (introductions, coordinates and
# photographs) are fetched from Wikipedia / Wikimedia Commons by
# build_content.py and stored with their source and retrieval date.
#
# Rules followed here: no prices, opening hours, phone numbers, distances or
# travel times are stated. Places are only described in widely documented
# terms.

CATEGORIES = [
    ("beaches", "Beaches & Islands", "Sea beaches, islands and the coast", "waves"),
    ("mountains", "Mountains & Hills", "Hill districts, peaks and viewpoints", "mountain"),
    ("forests", "Forests & Wildlife", "Mangroves, rainforests and national parks", "trees"),
    ("rivers", "Rivers & Waterfalls", "Clear rivers, stone beds and waterfalls", "droplets"),
    ("lakes", "Lakes & Haors", "Lakes, wetlands and seasonal haors", "sailboat"),
    ("historical", "Historical & Archaeological Places", "Forts, palaces and ancient sites", "landmark"),
    ("religious", "Religious & Cultural Places", "Mosques, temples, shrines and heritage", "church"),
    ("adventure", "Adventure & Outdoor Activities", "Treks, boat trips and camping", "tent"),
    ("tea", "Tea Gardens & Natural Landscapes", "Tea estates, hills and countryside views", "leaf"),
]

DIVISIONS = ["Barishal", "Chattogram", "Dhaka", "Khulna", "Mymensingh",
             "Rajshahi", "Rangpur", "Sylhet"]

# Best time to visit, per primary category (general seasonal guidance).
BEST_TIME = {
    "beaches": "The dry season, roughly November to March, usually has calmer seas and pleasant weather. Check cyclone warnings before and after the monsoon.",
    "mountains": "The cool, dry months from about October to March are the most comfortable. The monsoon makes the hills green but roads and trails slippery.",
    "forests": "The cooler months from about November to February are the most comfortable. In the monsoon the forest is lush but trails are muddy and leeches are common.",
    "rivers": "Rivers and waterfalls are fullest during and just after the monsoon, roughly June to October. In the dry season the water can be shallow.",
    "lakes": "Haors and wetlands are at their widest during the monsoon, roughly June to September. Migratory birds are easiest to see in winter.",
    "historical": "The cool, dry months from about November to February are best for walking around open sites.",
    "religious": "Can be visited all year. The cool, dry months from about November to February are most comfortable.",
    "adventure": "The dry season, roughly October to March, is safest for trekking. Many routes become difficult or closed in the monsoon.",
    "tea": "Pleasant all year. The gardens are greenest during and just after the monsoon.",
}

SAFETY = {
    "beaches": [
        ("Swim only at guarded spots", "Swim where lifeguards or flags show it is safe. Rip currents and changing tides can be dangerous."),
        ("Avoid the water after dark", "Do not swim at night or when the sea is rough, and follow local warning signals."),
    ],
    "mountains": [
        ("Carry identification", "Carry your NID or passport. There are security checkpoints in the hill districts, and foreign visitors may need prior permission for some areas."),
        ("Follow local instructions", "Follow the instructions of the local administration and security forces, and travel with a registered guide where required."),
    ],
    "forests": [
        ("Go with a guide", "Stay on marked trails and go with a local guide in dense forest."),
        ("Protect against insects", "Use insect repellent. Leeches are common during the monsoon."),
    ],
    "rivers": [
        ("Wear a life jacket", "Wear a life jacket on boats. Currents can be strong after heavy rain."),
        ("Watch your footing", "Wet stones are slippery. Do not swim in fast-flowing water."),
    ],
    "lakes": [
        ("Wear a life jacket", "Wear a life jacket on boats and avoid travelling on open water in storms."),
        ("Check the weather", "Sudden storms are common in the monsoon. Check the forecast before long boat trips."),
    ],
    "historical": [
        ("Respect the site", "Do not climb on or damage protected structures. Rules on photography and entry may apply."),
    ],
    "religious": [
        ("Dress modestly", "Dress modestly, remove shoes where required and avoid disturbing worshippers during prayers."),
    ],
    "adventure": [
        ("Use a registered guide", "Use a registered guide and tell someone your route. Mobile coverage can be limited."),
        ("Check permissions", "Some routes need permission from the local administration. Rules change, so check before you go."),
    ],
    "tea": [
        ("Respect private estates", "Tea gardens are working estates. Ask before entering and respect the workers and their homes."),
    ],
}

BORDER_TIP = ("Stay away from the border", "This area is close to the India border. Do not cross border markers and follow the instructions of the Border Guard Bangladesh (BGB).")
EMERGENCY_TIP = ("Emergency number", "In an emergency in Bangladesh, call 999 for police, fire service and ambulance.")

ACCOMMODATION_DEFAULT = {
    "city": "Hotels and guesthouses are available in the nearby town or city. Book ahead during holidays.",
}

# id, wiki candidates, name, district, division, categories (first = primary),
# featured, popularity rank (None = not ranked), why famous, activities,
# transport [(mode, text)], accommodation, food, best-time override,
# extra safety tips, attractions [(id, name, wiki candidates, category, note)],
# search aliases.
D = []


def add(id, wiki, name, district, division, cats, why, activities, transport,
        stay, food, *, featured=False, rank=None, best=None, safety=(),
        attractions=(), aliases=(), border=False, upazila=None):
    D.append(dict(id=id, wiki=wiki if isinstance(wiki, list) else [wiki],
                  name=name, district=district, division=division,
                  categories=cats, why=why, activities=activities,
                  transport=transport, stay=stay, food=food, featured=featured,
                  rank=rank, best=best, safety=list(safety),
                  attractions=list(attractions), aliases=list(aliases),
                  border=border, upazila=upazila))


# ------------------------------------------------------------- Chattogram --
add("coxs-bazar", ["Cox's Bazar Beach", "Cox's Bazar"], "Cox's Bazar", "Cox's Bazar", "Chattogram",
    ["beaches"],
    "Famous for its very long, unbroken sandy sea beach on the Bay of Bengal, the country's best-known seaside destination.",
    ["Walking and relaxing on the beach", "Watching the sunset", "Drives along Marine Drive", "Seafood meals", "Visits to Buddhist temples nearby"],
    [("air", "Flights connect Dhaka with Cox's Bazar Airport."),
     ("rail", "Trains run to Cox's Bazar railway station from Dhaka and Chattogram."),
     ("road", "Intercity buses run from Dhaka, Chattogram and other cities."),
     ("local", "Auto-rickshaws, CNGs and hired cars are used around town and along Marine Drive.")],
    "A wide range of hotels, guesthouses and resorts in Cox's Bazar town and along Marine Drive. Book ahead for holidays and winter weekends.",
    [("Seafood", "Fresh fish, prawns, crab and lobster are served in many beachside restaurants."),
     ("Dried fish (shutki)", "Shutki markets sell dried fish, a coastal speciality.")],
    featured=True, rank=1,
    attractions=[
        ("laboni-beach", "Laboni Beach", [], "beaches", "The main and busiest beach point close to the town centre."),
        ("sugandha-beach", "Sugandha Beach", ["Sugandha Beach"], "beaches", "A popular beach point in Cox's Bazar town with shops and eateries nearby."),
        ("inani-beach-attr", "Inani Beach", ["Inani Beach"], "beaches", "A quieter beach south of the town, known for coral stones exposed at low tide."),
        ("himchari", "Himchari", ["Himchari National Park"], "forests", "A national park of hills, forest and a seasonal waterfall beside Marine Drive."),
        ("marine-drive", "Marine Drive", ["Cox's Bazar–Teknaf Marine Drive", "Marine Drive, Cox's Bazar", "Marine Drive (Cox's Bazar)"], "adventure", "A coastal road running south from Cox's Bazar towards Teknaf between the hills and the sea."),
        ("ramu", "Ramu Buddhist temples", ["Ramu Upazila", "Ramu, Cox's Bazar"], "religious", "Ramu has several historic Buddhist monasteries and temples."),
        ("maheshkhali", "Maheshkhali Island", ["Maheshkhali Island", "Maheshkhali Upazila"], "beaches", "A hilly island reached by boat, known for the Adinath Temple and salt and dried-fish production."),
    ],
    aliases=["Coxs Bazar", "Kolatoli", "Laboni", "Sugandha"])

add("inani-beach", "Inani Beach", "Inani Beach", "Cox's Bazar", "Chattogram", ["beaches"],
    "Known for its cleaner, quieter shore and the coral stones that appear at low tide.",
    ["Walking among the coral stones at low tide", "Sunset watching", "Drive along Marine Drive"],
    [("road", "Reached from Cox's Bazar town by road along Marine Drive."),
     ("local", "Hire a CNG, jeep or car from Cox's Bazar for the day.")],
    "A few resorts are located near Inani; most visitors stay in Cox's Bazar town.",
    [("Seafood", "Fresh seafood is available at eateries along Marine Drive and in Cox's Bazar.")],
    rank=8, aliases=["Inani"], upazila="Ukhia")

add("himchari", "Himchari National Park", "Himchari", "Cox's Bazar", "Chattogram", ["forests", "rivers"],
    "A protected area of hills and forest beside the sea, with views over the beach and a seasonal waterfall.",
    ["Climbing the hill viewpoint", "Visiting the waterfall in the rainy season", "Short forest walks"],
    [("road", "Located beside Marine Drive, south of Cox's Bazar town."),
     ("local", "Hire a CNG or car from Cox's Bazar.")],
    "No accommodation inside the park; stay in Cox's Bazar.",
    [("Seafood", "Eat in Cox's Bazar or along Marine Drive.")],
    rank=None, aliases=["Himchori"])

add("saint-martins", ["St. Martin's Island", "Saint Martin's Island"], "Saint Martin's Island", "Cox's Bazar", "Chattogram",
    ["beaches"],
    "Bangladesh's only coral island, known for its clear water, coral and coconut trees.",
    ["Walking around the island", "Watching the sunset", "Seeing coral at low tide (look, don't touch)"],
    [("road", "Travel by road to Teknaf or Cox's Bazar."),
     ("water", "Sea vessels carry visitors to the island only in the season and on the terms the government permits.")],
    "Resorts and cottages are available on the island, but overnight stays may be restricted. Check the current rules.",
    [("Seafood and coconut", "Fresh fish and coconut water are popular on the island.")],
    featured=True, rank=4,
    best="Visits are only allowed in the tourist season set by the government, normally in the dry winter months.",
    safety=[("Check current access rules", "Visits are regulated to protect the island's ecology. Rules on dates, visitor numbers and overnight stays have changed in recent seasons, so check the latest government notice before planning."),
            ("Protect the coral", "Do not collect or stand on coral, and do not leave plastic waste.")],
    aliases=["Saint Martin", "St Martin", "Narikel Jinjira", "Chera Dwip"], upazila="Teknaf")

add("sajek-valley", "Sajek Valley", "Sajek Valley", "Rangamati", "Chattogram", ["mountains", "adventure"],
    "Famous for views of rolling hills and clouds from a high ridge, especially at sunrise.",
    ["Watching sunrise over the clouds", "Visiting Konglak hill", "Walking through the village"],
    [("road", "Take a bus to Khagrachhari, then a jeep (chander gari) via Dighinala."),
     ("local", "Part of the road is travelled with security escorts at set times. Check the schedule locally.")],
    "Cottages and resorts on the ridge. Rooms fill up on weekends and holidays, so book ahead.",
    [("Bamboo chicken", "Chicken cooked in bamboo is a well-known local dish."),
     ("Indigenous cuisine", "Try dishes of the local Lushai, Pangkhua and Tripura communities.")],
    featured=True, rank=3, aliases=["Sajek", "Ruilui"], upazila="Baghaichhari",
    attractions=[("konglak-hill", "Konglak Hill", ["Konglak"], "mountains", "A hilltop village above Sajek, reached on foot.")])

add("bandarban", ["Bandarban", "Bandarban District"], "Bandarban", "Bandarban", "Chattogram", ["mountains", "adventure"],
    "A hill district of high peaks, waterfalls and indigenous cultures, popular for trekking.",
    ["Visiting hill viewpoints", "Trekking with a registered guide", "Boat trips on the Sangu river", "Visiting the Buddhist golden temple"],
    [("road", "Buses run from Dhaka and Chattogram to Bandarban town."),
     ("local", "Jeeps (chander gari) are hired for trips to viewpoints.")],
    "Hotels in Bandarban town and resorts on the hills outside town.",
    [("Indigenous cuisine", "Marma and other indigenous dishes, bamboo shoots and hill fruits.")],
    featured=True, rank=5,
    attractions=[
        ("nilachal", "Nilachal", [], "mountains", "A viewpoint near Bandarban town."),
        ("meghla", "Meghla Parjatan Complex", ["Meghla"], "lakes", "A lake park with hanging bridges near the town."),
        ("golden-temple", "Buddha Dhatu Jadi (Golden Temple)", ["Buddha Dhatu Jadi"], "religious", "A Buddhist temple on a hilltop near Bandarban town."),
        ("nilgiri-attr", "Nilgiri", ["Nilgiri, Bandarban", "Nilgiri (Bangladesh)", "Nilgiri Hills (Bangladesh)"], "mountains", "A high viewpoint on the Thanchi road."),
        ("shoilo-propat", "Shoilo Propat", ["Shoilo Propat"], "rivers", "A small waterfall beside the Thanchi road."),
    ],
    safety=[("Trekking permissions", "Some remote routes need registration with the local administration and a registered guide.")])

add("nilgiri", ["Nilgiri, Bandarban", "Nilgiri (Bangladesh)", "Nilgiri Hills (Bangladesh)"], "Nilgiri", "Bandarban", "Chattogram",
    ["mountains"],
    "One of the highest tourist viewpoints in Bangladesh, often above the clouds.",
    ["Watching clouds and sunrise", "Photography"],
    [("road", "Reached from Bandarban town by jeep on the Thanchi road.")],
    "A resort at the viewpoint is run by the army; otherwise stay in Bandarban town.",
    [("Local food", "Limited options at the top; eat in Bandarban town.")],
    rank=None, upazila="Thanchi")

add("nafakhum", ["Nafakhum", "Nafa-khum"], "Nafakhum", "Bandarban", "Chattogram", ["rivers", "adventure"],
    "One of the largest waterfalls in Bangladesh by volume, in a remote part of Bandarban.",
    ["Boat trip on the Sangu river", "Trek to the waterfall with a guide"],
    [("road", "Travel from Bandarban town to Thanchi by road."),
     ("water", "From Thanchi, travel by boat on the Sangu river to Remakri, then walk with a registered guide.")],
    "Basic guesthouses and village homestays in Remakri and Thanchi.",
    [("Simple local meals", "Food options are basic, so carry dry snacks and water.")],
    rank=None, upazila="Thanchi",
    safety=[("Use a registered guide", "Register at Thanchi and travel with a registered guide. Boat travel stops when the river is too high.")])

add("boga-lake", ["Boga Lake", "Bogakain Lake"], "Boga Lake", "Bandarban", "Chattogram", ["lakes", "adventure"],
    "A natural lake high in the hills of Ruma, surrounded by Bawm villages.",
    ["Hiking to the lake", "Staying in a village cottage", "Trekking onward to nearby peaks with a guide"],
    [("road", "Travel from Bandarban to Ruma by road, then on by jeep or on foot."),
     ("local", "Registration and a guide are required from Ruma.")],
    "Simple cottages run by the local Bawm community near the lake.",
    [("Village meals", "Simple meals are prepared by the cottage hosts.")],
    rank=None, aliases=["Bogakain"], upazila="Ruma",
    safety=[("Use a registered guide", "Register at Ruma and travel with a registered guide.")])

add("rangamati", ["Rangamati", "Rangamati Hill District"], "Rangamati", "Rangamati", "Chattogram", ["lakes", "religious"],
    "A lake-side hill town, known for the hanging bridge, boat trips and Chakma culture.",
    ["Boat trips on Kaptai Lake", "Crossing the hanging bridge", "Visiting Rajban Vihara", "Shopping for handwoven textiles"],
    [("road", "Buses run from Chattogram and Dhaka."),
     ("water", "Boats are hired at the ghats for trips on the lake.")],
    "Hotels in Rangamati town and lake-side resorts.",
    [("Indigenous cuisine", "Chakma dishes, bamboo shoots and lake fish."),
     ("Handwoven textiles", "Local weaving is a well-known craft.")],
    rank=9,
    attractions=[("hanging-bridge", "Hanging Bridge", ["Rangamati Hanging Bridge"], "lakes", "A suspension bridge over the lake, a symbol of Rangamati."),
                 ("rajban-vihara", "Rajban Vihara", ["Rajban Vihara"], "religious", "A major Buddhist monastery in Rangamati.")])

add("kaptai-lake", "Kaptai Lake", "Kaptai Lake", "Rangamati", "Chattogram", ["lakes"],
    "The largest man-made lake in Bangladesh, created by the Kaptai dam, with green hills and islands.",
    ["Boat trips", "Visiting lake-side restaurants and islands", "Photography"],
    [("road", "Reached by road from Chattogram or Rangamati."),
     ("water", "Boats are hired from Rangamati or Kaptai.")],
    "Resorts near Kaptai and hotels in Rangamati.",
    [("Lake fish", "Fresh fish from the lake is served in local restaurants.")],
    rank=None)

add("patenga", ["Patenga", "Patenga Sea Beach"], "Patenga Beach", "Chattogram", "Chattogram", ["beaches"],
    "A city beach at the mouth of the Karnaphuli river, popular in the evenings.",
    ["Evening walks", "Watching ships", "Street food"],
    [("local", "Within Chattogram city; reached by CNG, bus or ride-hailing.")],
    "Stay in Chattogram city.",
    [("Mezban beef", "Chattogram's mezbani beef is a famous regional dish."),
     ("Street food", "Snack stalls line the beach in the evening.")],
    rank=None)

add("mainamati", ["Mainamati"], "Mainamati", "Cumilla", "Chattogram", ["historical"],
    "An archaeological area with remains of Buddhist monasteries, including Shalban Vihara.",
    ["Visiting the excavated monasteries", "Visiting the site museum"],
    [("road", "Near Cumilla city on the Dhaka–Chattogram highway."),
     ("rail", "Trains run to Cumilla.")],
    "Hotels in Cumilla city.",
    [("Rasmalai", "Cumilla is famous for its rasmalai.")],
    rank=None,
    attractions=[("shalban-vihara", "Shalban Vihara", ["Shalban Vihara"], "historical", "A large excavated Buddhist monastery."),
                 ("war-cemetery", "Mainamati War Cemetery", ["Mainamati War Cemetery"], "historical", "A Second World War cemetery.")])

# ----------------------------------------------------------------- Sylhet --
add("sylhet", "Sylhet", "Sylhet", "Sylhet", "Sylhet", ["religious", "tea"],
    "A green city of tea estates and important shrines, the gateway to the hills and rivers of the north-east.",
    ["Visiting the shrine of Shah Jalal", "Walking in tea gardens", "Day trips to Jaflong, Ratargul and Bholaganj"],
    [("air", "Flights connect Dhaka with Osmani International Airport."),
     ("rail", "Trains run from Dhaka and Chattogram."),
     ("road", "Intercity buses run from Dhaka.")],
    "A wide range of hotels in Sylhet city and resorts outside it.",
    [("Satkora curry", "Beef or fish cooked with satkora, a local citrus."),
     ("Tea", "Sylhet's tea gardens produce much of the country's tea.")],
    featured=True, rank=2,
    attractions=[("shah-jalal-dargah", "Shrine of Shah Jalal", ["Shrine of Shah Jalal", "Dargah of Shah Jalal"], "religious", "The shrine of the 14th-century Sufi saint Shah Jalal."),
                 ("malnicherra", "Malnicherra Tea Estate", ["Malnicherra Tea Estate"], "tea", "A tea estate on the edge of Sylhet city."),
                 ("keane-bridge", "Keane Bridge", ["Keane Bridge"], "historical", "A historic bridge over the Surma river.")],
    aliases=["Srihatta"])

add("jaflong", "Jaflong", "Jaflong", "Sylhet", "Sylhet", ["rivers"],
    "Known for the clear Piyain river, its stones and the hills of Meghalaya across the border.",
    ["Boat rides on the river", "Walking on the stone beds", "Visiting the Khasi villages and betel-leaf gardens"],
    [("road", "Reached from Sylhet city by road (car, CNG or bus).")],
    "A few hotels and resorts near Jaflong; most visitors stay in Sylhet.",
    [("Local food", "Simple restaurants near the river serve rice and curry.")],
    rank=6, border=True, upazila="Gowainghat")

add("sadapathor", "Bholaganj", "Sadapathor (Bholaganj)", "Sylhet", "Sylhet", ["rivers"],
    "Famous for its white stones ('sada pathor') and clear water flowing down from the hills.",
    ["Boat trip to the stone field", "Wading in the clear water"],
    [("road", "Travel by road from Sylhet city to Bholaganj."),
     ("water", "Boats are hired at Bholaganj to reach the stone field.")],
    "Stay in Sylhet city.",
    [("Local food", "Small eateries near the boat ghat.")],
    rank=None, border=True, upazila="Companiganj", aliases=["Sada Pathor", "Sadapathar", "Bholaganj"])

add("bichanakandi", "Bichanakandi", "Bichanakandi", "Sylhet", "Sylhet", ["rivers"],
    "A stony river bed where streams from the Meghalaya hills meet, with clear water in the rainy season.",
    ["Boat ride to the stone bed", "Wading in the water"],
    [("road", "Travel by road from Sylhet city towards Companiganj."),
     ("water", "Boats are hired locally to reach the site.")],
    "Stay in Sylhet city.",
    [("Local food", "Simple food stalls near the site.")],
    rank=None, border=True, upazila="Companiganj")

add("ratargul", "Ratargul Swamp Forest", "Ratargul Swamp Forest", "Sylhet", "Sylhet", ["forests", "lakes"],
    "A freshwater swamp forest whose trees stand in water during the monsoon.",
    ["Boat ride through the flooded forest", "Climbing the watchtower"],
    [("road", "Travel by road from Sylhet city."),
     ("water", "Small boats are hired locally to go through the forest.")],
    "Stay in Sylhet city; a few resorts are nearby.",
    [("Local food", "Eat in Sylhet city.")],
    rank=7, upazila="Gowainghat", aliases=["Ratargul"],
    best="Best in the monsoon, roughly June to September, when the forest stands in water.")

add("lalakhal", "Lalakhal", "Lalakhal", "Sylhet", "Sylhet", ["rivers"],
    "Known for the blue-green water of the Sari river flowing from the hills.",
    ["Boat ride on the Sari river", "Visiting nearby tea gardens"],
    [("road", "Travel by road from Sylhet city towards Jaintiapur."),
     ("water", "Boats are hired at the ghat.")],
    "Stay in Sylhet; a few resorts are near Lalakhal.",
    [("Local food", "Eat in Sylhet or at small restaurants near the ghat.")],
    rank=None, border=True, upazila="Jaintiapur", aliases=["Lala Khal"])

add("tanguar-haor", "Tanguar Haor", "Tanguar Haor", "Sunamganj", "Sylhet", ["lakes"],
    "A vast wetland of international importance (a Ramsar site), known for migratory birds and houseboat trips.",
    ["Houseboat trips", "Bird watching in winter", "Visiting Niladri Lake and Barikka Tila nearby"],
    [("road", "Travel by road to Sunamganj, then on to Tahirpur."),
     ("water", "Houseboats and local boats leave from Tahirpur.")],
    "Most visitors stay on houseboats; there are hotels in Sunamganj.",
    [("Haor fish", "Fresh fish from the haor is served on houseboats.")],
    rank=10, upazila="Tahirpur",
    attractions=[("niladri-lake", "Niladri Lake", ["Niladri Lake"], "lakes", "A blue lake formed in an old limestone quarry."),
                 ("barikka-tila", "Barikka Tila", ["Barikka Tila"], "mountains", "A hill viewpoint near the border.")],
    safety=[("No plastic waste", "Tanguar Haor is a protected wetland. Do not leave plastic or disturb birds.")])

add("srimangal", ["Sreemangal", "Sreemangal Upazila"], "Srimangal", "Moulvibazar", "Sylhet", ["tea", "forests"],
    "Known as the tea capital of Bangladesh, with tea estates, forests and lakes.",
    ["Walking in tea estates", "Trying seven-layer tea", "Visiting Lawachara National Park", "Visiting Baikka Beel"],
    [("rail", "Trains on the Dhaka–Sylhet line stop at Srimangal."),
     ("road", "Buses run from Dhaka and Sylhet.")],
    "Hotels in town and many resorts among the tea gardens.",
    [("Seven-layer tea", "Multi-layered colourful tea is a famous local speciality."),
     ("Tea", "Fresh tea from the local estates.")],
    featured=True, rank=11, aliases=["Sreemangal"],
    attractions=[("baikka-beel", "Baikka Beel", ["Baikka Beel"], "lakes", "A wetland sanctuary known for birds."),
                 ("lawachara-attr", "Lawachara National Park", ["Lawachara National Park"], "forests", "A rainforest park near Srimangal.")])

add("lawachara", "Lawachara National Park", "Lawachara National Park", "Moulvibazar", "Sylhet", ["forests"],
    "A tropical forest known for the western hoolock gibbon and other wildlife.",
    ["Guided forest walks", "Wildlife and bird watching", "Visiting the Khasi village"],
    [("road", "Reached by road from Srimangal."),
     ("rail", "The Dhaka–Sylhet railway runs through the park; the nearest station is Srimangal.")],
    "Stay in Srimangal.",
    [("Local food", "Eat in Srimangal.")],
    rank=None, upazila="Kamalganj")

add("madhabkunda", ["Madhabkunda Waterfall", "Madhabkunda"], "Madhabkunda Waterfall", "Moulvibazar", "Sylhet", ["rivers"],
    "One of the best-known waterfalls in Bangladesh, inside an eco-park.",
    ["Viewing the waterfall", "Walking in the eco-park"],
    [("road", "Reached by road from Moulvibazar, Kulaura or Sylhet.")],
    "Stay in Moulvibazar, Srimangal or Sylhet.",
    [("Local food", "Small eateries at the eco-park.")],
    rank=None, upazila="Barlekha")

add("hakaluki-haor", "Hakaluki Haor", "Hakaluki Haor", "Moulvibazar", "Sylhet", ["lakes"],
    "One of the largest haor wetlands in Bangladesh, important for winter migratory birds.",
    ["Boat trips", "Bird watching in winter"],
    [("road", "Reached by road from Moulvibazar or Sylhet."),
     ("water", "Local boats are hired at the haor.")],
    "Stay in Moulvibazar or Sylhet.",
    [("Haor fish", "Fresh freshwater fish.")],
    rank=None)

# ----------------------------------------------------------------- Khulna --
add("sundarbans", "Sundarbans", "Sundarbans", "Bagerhat", "Khulna", ["forests", "adventure"],
    "The world's largest mangrove forest, a UNESCO World Heritage Site and home of the Bengal tiger.",
    ["Guided boat tours", "Wildlife watching (deer, crocodiles, birds)", "Visiting Karamjal and Kotka"],
    [("road", "Travel to Khulna or Mongla by bus or train."),
     ("water", "Enter the forest on a guided boat tour from Khulna or Mongla with a licensed operator.")],
    "Most visitors stay aboard tour boats; hotels in Khulna and Mongla.",
    [("Chui jhal", "Khulna's meat curry cooked with chui jhal (a local pepper vine)."),
     ("Fish and prawns", "River fish and prawns are common.")],
    featured=True, rank=12,
    best="The tour season is the cool, dry winter, roughly November to February.",
    safety=[("Licensed operators only", "Enter only with a licensed tour operator and the Forest Department's permit. Never leave the group in the forest.")],
    attractions=[("karamjal", "Karamjal", ["Karamjal"], "forests", "A wildlife centre at the edge of the forest near Mongla."),
                 ("kotka", "Kotka", [], "forests", "A forest station and beach area in the south of the Sundarbans.")])

add("sixty-dome-mosque", ["Sixty Dome Mosque", "Shait Gumbad Mosque"], "Sixty Dome Mosque", "Bagerhat", "Khulna",
    ["historical", "religious"],
    "A 15th-century mosque and the best-known monument of the Mosque City of Bagerhat, a UNESCO World Heritage Site.",
    ["Visiting the mosque and museum", "Seeing other monuments of the historic Mosque City"],
    [("road", "Buses run to Bagerhat from Khulna and Dhaka.")],
    "Hotels in Bagerhat and Khulna.",
    [("Chui jhal", "Try the chui jhal curries of the Khulna region.")],
    rank=13, aliases=["Shat Gombuj", "Shat Gambuj", "Bagerhat"],
    attractions=[("khan-jahan-tomb", "Tomb of Khan Jahan Ali", ["Tomb of Khan Jahan Ali", "Khan Jahan Ali"], "religious", "The tomb of the founder of the historic city.")])

add("shilaidaha", ["Shilaidaha Kuthibari", "Kuthibari"], "Shilaidaha Kuthibari", "Kushtia", "Khulna", ["historical", "religious"],
    "A house where Rabindranath Tagore lived and wrote, now a museum.",
    ["Visiting the museum house", "Walking by the Padma"],
    [("road", "Reached by road from Kushtia town.")],
    "Hotels in Kushtia.",
    [("Tilkhaja", "Kushtia is known for tilkhaja, a sesame sweet.")],
    rank=None, upazila="Kumarkhali", aliases=["Tagore"])

add("lalon-akhra", ["Lalon Shah Shrine", "Lalon", "Lalon Shah"], "Lalon's Akhra (Shrine of Lalon)", "Kushtia", "Khulna",
    ["religious"],
    "The shrine of the mystic poet and Baul singer Lalon, a centre of Baul music.",
    ["Listening to Baul music", "Visiting the shrine"],
    [("road", "Located at Cheuria near Kushtia town.")],
    "Hotels in Kushtia.",
    [("Tilkhaja", "A sesame sweet from Kushtia.")],
    rank=None, aliases=["Lalon", "Cheuria", "Baul"])

# --------------------------------------------------------------- Barishal --
add("kuakata", "Kuakata", "Kuakata", "Patuakhali", "Barishal", ["beaches"],
    "A sea beach known for views of both sunrise and sunset over the Bay of Bengal.",
    ["Watching sunrise and sunset", "Visiting Rakhine villages and Buddhist temples", "Motorbike rides along the beach"],
    [("road", "Buses run from Dhaka via the Padma Bridge."),
     ("water", "Overnight launches run from Dhaka to Patuakhali, then continue by road.")],
    "Hotels and resorts near the beach.",
    [("Seafood", "Fresh fish and crab are served at beach restaurants.")],
    featured=True, rank=14, upazila="Kalapara", aliases=["Sagar Kannya"])

add("durga-sagar", "Durga Sagar", "Durga Sagar", "Barishal", "Barishal", ["lakes", "historical"],
    "One of the largest historic ponds (dighi) in southern Bangladesh, surrounded by trees.",
    ["Walking around the lake", "Bird watching in winter"],
    [("road", "Reached by road from Barishal city."),
     ("water", "Overnight launches run from Dhaka to Barishal.")],
    "Hotels in Barishal city.",
    [("River fish", "Hilsa and other river fish are popular in Barishal.")],
    rank=None, upazila="Babuganj")

add("guthia-mosque", ["Guthia Mosque", "Baitul Aman Jame Masjid"], "Guthia Mosque", "Barishal", "Barishal", ["religious"],
    "A large modern mosque complex known for its architecture and ponds.",
    ["Visiting the mosque complex", "Photography"],
    [("road", "Reached by road from Barishal city.")],
    "Hotels in Barishal city.",
    [("River fish", "Hilsa and other river fish.")],
    rank=None, upazila="Wazirpur", aliases=["Baitul Aman"])

# --------------------------------------------------------------- Rajshahi --
add("mahasthangarh", "Mahasthangarh", "Mahasthangarh", "Bogura", "Rajshahi", ["historical"],
    "One of the earliest urban archaeological sites in Bangladesh, the ancient city of Pundranagara.",
    ["Walking the ancient city walls", "Visiting the site museum", "Seeing nearby mounds such as Gokul Medh"],
    [("road", "Reached by road from Bogura town."),
     ("rail", "Trains run to Bogura.")],
    "Hotels in Bogura.",
    [("Bogura doi", "Bogura is famous for its sweet yoghurt (doi).")],
    rank=15, upazila="Shibganj",
    attractions=[("gokul-medh", "Gokul Medh", ["Gokul Medh"], "historical", "An ancient brick mound near Mahasthangarh.")])

add("paharpur", ["Somapura Mahavihara", "Paharpur"], "Paharpur (Somapura Mahavihara)", "Naogaon", "Rajshahi", ["historical"],
    "The remains of a great Buddhist monastery, a UNESCO World Heritage Site.",
    ["Walking around the monastery ruins", "Visiting the site museum"],
    [("road", "Reached by road from Naogaon or Joypurhat."),
     ("rail", "The nearest railway station is at Jamalganj.")],
    "Hotels in Naogaon or Joypurhat; a guesthouse at the site.",
    [("Local sweets", "Try the sweets of the Rajshahi region.")],
    rank=16, upazila="Badalgachhi", aliases=["Somapura"])

add("puthia", ["Puthia Temple Complex", "Puthia"], "Puthia Temple Complex", "Rajshahi", "Rajshahi", ["religious", "historical"],
    "A group of historic Hindu temples and a palace with terracotta decoration.",
    ["Visiting the temples and palace", "Photography of terracotta work"],
    [("road", "Reached by road from Rajshahi city.")],
    "Hotels in Rajshahi city.",
    [("Mangoes", "Rajshahi is famous for mangoes in summer.")],
    rank=None)

add("natore-rajbari", ["Natore Rajbari"], "Natore Rajbari", "Natore", "Rajshahi", ["historical"],
    "A historic palace complex of the Natore Raj family with ponds and gardens.",
    ["Walking around the palace grounds"],
    [("road", "Reached by road from Rajshahi or Dhaka."),
     ("rail", "Trains run to Natore.")],
    "Hotels in Natore or Rajshahi.",
    [("Kacha golla", "Natore is famous for kacha golla, a soft sweet.")],
    rank=None)

# ----------------------------------------------------------------- Rangpur --
add("tetulia", ["Tetulia Upazila", "Tetulia"], "Tetulia (Kanchenjunga view)", "Panchagarh", "Rangpur", ["tea", "mountains"],
    "The northernmost part of Bangladesh, where Kanchenjunga can be seen on clear days, with tea gardens nearby.",
    ["Watching Kanchenjunga at sunrise on clear days", "Visiting tea gardens", "Seeing the Mohananda river and Banglabandha"],
    [("road", "Buses run from Dhaka to Panchagarh and Tetulia."),
     ("rail", "Trains run to Panchagarh.")],
    "Guesthouses in Tetulia and hotels in Panchagarh.",
    [("Local food", "Simple local restaurants.")],
    rank=17, border=True, aliases=["Kanchanjungha", "Kanchenjunga", "Panchagarh"],
    best="The mountain is most often visible on clear mornings, roughly October to November.")

add("kantajew-temple", ["Kantajew Temple", "Kantaji Temple"], "Kantajew Temple", "Dinajpur", "Rangpur", ["religious", "historical"],
    "An 18th-century Hindu temple famous for its terracotta panels.",
    ["Viewing the terracotta work", "Photography"],
    [("road", "Reached by road from Dinajpur town.")],
    "Hotels in Dinajpur.",
    [("Litchi and rice", "Dinajpur is known for litchi in summer and fragrant rice.")],
    rank=18, upazila="Kaharole", aliases=["Kantaji", "Kantanagar"])

add("tajhat-palace", "Tajhat Palace", "Tajhat Palace", "Rangpur", "Rangpur", ["historical"],
    "A palace from the early 20th century that now houses a museum.",
    ["Visiting the palace museum"],
    [("road", "Within Rangpur city."),
     ("air", "The nearest airport is Saidpur.")],
    "Hotels in Rangpur city.",
    [("Haribhanga mango", "Rangpur is known for the haribhanga mango in summer.")],
    rank=None)

# -------------------------------------------------------------- Mymensingh --
add("birishiri", "Birishiri", "Birishiri", "Netrokona", "Mymensingh", ["rivers", "tea"],
    "Known for the Someshwari river, china clay hills and the culture of the Garo and Hajong communities.",
    ["Visiting the china clay hills and blue lake", "Walking by the Someshwari river", "Learning about Garo culture"],
    [("road", "Buses run from Dhaka to Durgapur via Netrokona.")],
    "Guesthouses in Birishiri and Durgapur.",
    [("Balish mishti", "Netrokona is known for balish mishti, a large sweet.")],
    rank=None, upazila="Durgapur", border=True)

add("shashi-lodge", "Shashi Lodge", "Shashi Lodge", "Mymensingh", "Mymensingh", ["historical"],
    "A historic zamindar palace in Mymensingh city with gardens and a fountain.",
    ["Visiting the palace grounds", "Walking by the Brahmaputra"],
    [("rail", "Trains run from Dhaka to Mymensingh."),
     ("road", "Buses run from Dhaka.")],
    "Hotels in Mymensingh city.",
    [("Monda", "The monda of nearby Muktagachha is a famous sweet.")],
    rank=None)

# ------------------------------------------------------------------ Dhaka --
add("lalbagh-fort", "Lalbagh Fort", "Lalbagh Fort", "Dhaka", "Dhaka", ["historical"],
    "An incomplete 17th-century Mughal fort in Old Dhaka.",
    ["Walking in the fort gardens", "Visiting the tomb of Pari Bibi and the museum"],
    [("local", "In Old Dhaka; reached by rickshaw, CNG or ride-hailing.")],
    "Hotels across Dhaka.",
    [("Old Dhaka food", "Old Dhaka is famous for kacchi biryani and bakarkhani.")],
    featured=True, rank=19)

add("ahsan-manzil", "Ahsan Manzil", "Ahsan Manzil", "Dhaka", "Dhaka", ["historical"],
    "The pink palace of the Nawabs of Dhaka on the Buriganga, now a museum.",
    ["Visiting the palace museum", "Seeing the Buriganga river"],
    [("local", "In Old Dhaka; reached by rickshaw, CNG or ride-hailing.")],
    "Hotels across Dhaka.",
    [("Old Dhaka food", "Kacchi biryani, bakarkhani and other Old Dhaka dishes.")],
    rank=20, aliases=["Pink Palace"])

add("star-mosque", "Star Mosque", "Star Mosque (Tara Masjid)", "Dhaka", "Dhaka", ["religious"],
    "A mosque in Old Dhaka decorated with star-patterned mosaic tiles.",
    ["Viewing the mosaic decoration"],
    [("local", "In Old Dhaka; reached by rickshaw or CNG.")],
    "Hotels across Dhaka.",
    [("Old Dhaka food", "Try the food of Old Dhaka nearby.")],
    rank=None, aliases=["Tara Masjid"])

add("dhakeshwari-temple", "Dhakeshwari Temple", "Dhakeshwari Temple", "Dhaka", "Dhaka", ["religious"],
    "A historic Hindu temple, regarded as the national temple of Bangladesh.",
    ["Visiting the temple", "Seeing Durga Puja celebrations in autumn"],
    [("local", "In Dhaka city; reached by rickshaw, CNG or ride-hailing.")],
    "Hotels across Dhaka.",
    [("Local food", "Many restaurants nearby in Old Dhaka.")],
    rank=None)

add("sonargaon", ["Sonargaon", "Panam City"], "Sonargaon", "Narayanganj", "Dhaka", ["historical", "religious"],
    "An ancient capital of Bengal, known for Panam City and the Folk Arts and Crafts Museum.",
    ["Walking through Panam City", "Visiting the Folk Arts and Crafts Museum"],
    [("road", "Reached by road from Dhaka.")],
    "Most visitors make a day trip from Dhaka.",
    [("Local sweets", "Sweet shops in the area.")],
    rank=21, aliases=["Panam Nagar", "Panam City"],
    attractions=[("panam-city", "Panam City", ["Panam City"], "historical", "A street of 19th-century merchant houses."),
                 ("folk-art-museum", "Folk Arts and Crafts Museum", ["Bangladesh Folk Arts and Crafts Foundation"], "religious", "A museum of Bengali folk art and crafts.")])

add("bhawal", "Bhawal National Park", "Bhawal National Park", "Gazipur", "Dhaka", ["forests"],
    "A national park of sal forest close to Dhaka, popular for picnics.",
    ["Forest walks", "Picnics"],
    [("road", "Reached by road from Dhaka via Gazipur.")],
    "Resorts near the park; many visitors make a day trip from Dhaka.",
    [("Local food", "Picnic food and roadside restaurants.")],
    rank=None)


# ------------------------------------------------------------ photo review --
# Every photo was reviewed by file name and source article. Files that do not
# show the destination (wrong place, people, maps, signs, plants) are rejected.
PHOTO_REJECT = {
    "Air to cox bazer.jpg", "Cox's bazar marine drive-6.JPG",
    "হিমছড়ি জাতীয় উদ্যান টপ ভিউ.jpg", "Aegopodium podagraria1 ies.jpg",
    "Blue Marine.jpg", "Nilgiri.jpg", "Mummified Body of the Top Mohanto.JPG",
    "Kaptai-Cantonment.jpg", "Bangladesh naval academy.JPG",
    "1st ODI of Irish cricket team in Bangladesh in 2022–40.jpg",
    "A Thundering Evening.jpg", "Akta Fall.JPG", "Atchafalaya Basin.jpg",
    "2009 Pristis microdon1.JPG",
    "A Sailboat in Sundarbans, West Bengal, India 07.jpg",
    "Save the sundarbans 20.jpg", "Griffins RFC Kotka 1.jpg",
    "Sixty Dome Mosque in Bagerhat Bangladesh.JPG",
    "Cyclone signal 7 Kuakata Sea Beach Patuakhali Bangladesh (2).JPG",
    "South Asia non political, with rivers.jpg", "Assam 1891.jpg",
    "Kan-temple-description.jpg", "Mymensingh Landscape 107.jpg",
    "All India Muslim League Founders.jpg", "2018 June 18, 13-51.jpg",
    "\"Shainjir Ektara\" a sculpture depicting Saint Lalon Shah.jpg",
    "Bayt al Mukarram.jpg",  # lead image of the Khan Jahan Ali article: a Dhaka mosque
}

# Commons files found by searching Commons for the destination by name
# (used where the article has no or too few suitable photos).
EXTRA_PHOTOS = {
    "nilgiri": ["Nilgiri, Bandarban, Bangladesh.jpg", "Nilgiri, Bandarban, Bangladesh 2.jpg",
                "Nilgiri, Bandarban, Bangladesh 3.jpg"],
    "boga-lake": ["Boga Lake at Bandarban, Bangladesh.JPG", "Boga lake 02.jpg",
                  "Boga Lake, Bandarban.jpg"],
    "bichanakandi": ["Bichanakandi Sylhet.jpg", "Landscape of Bichanakandi, Sylhet, Bangladesh.jpg",
                     "Bichanakandi Sylhet 01.jpg"],
    "shilaidaha": ["Shilaidaha Kuthibari Bangladesh.JPG", "Tagore Kuthibari.jpg",
                   "Shilaidaha Kuthibari Bangladesh (10).JPG"],
    "birishiri": ["Limestone lake, Birishiri, Netrokona.jpg", "Birishiri Durgapur Netrokona.jpg",
                  "Birishiri Tourist Spot- Natural Lake.jpg"],
    "lalakhal": ["Lalakhal, Sharighat, Sylhet, Bangladesh.jpg",
                 "Sari River, lalakhal, Sylhet, Banglaadesh.jpg",
                 "Boats at Lalakhal, Sylhet, Bangladesh.jpg"],
    "sundarbans": ["Boat, trees and water in Sundarbans.jpg",
                   "Little egret at Sundarbans East Wildlife Sanctuary.jpg",
                   "Rhesus macaque, Sundarbans South Wildlife Sanctuary 04.jpg"],
    "bandarban": ["Hills and canals at Bandarban.jpg",
                  "View of Nilachal hill after rain, Bandarban (2).jpg", "Bandarban 2025.jpg"],
    "patenga": ["Patenga Sea Beach in the late afternoon (2019) by MS Sakib.jpg",
                "Patenga beach at dusk 01.jpg"],
    "hakaluki-haor": ["Hakaluki Haor by Fardous Kabir 01.jpg", "Hakaluki Haor, Sylhet.jpg"],
}
# Destinations whose searched photos are better covers than the article's.
EXTRA_FIRST = {"sundarbans", "bandarban"}

ATTRACTION_PHOTOS = {
    "nilachal": "View of Nilachal hill after rain, Bandarban (2).jpg",
    "nilgiri-attr": "Nilgiri, Bandarban, Bangladesh.jpg",
}
