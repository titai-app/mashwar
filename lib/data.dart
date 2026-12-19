import 'package:flutter/material.dart';

class Item {
  final String id;
  final String name;
  final String desc;
  final int price;
  final String unit;
  const Item(this.id, this.name, this.desc, this.price, this.unit);
}

class Store {
  final String id;
  final String name;
  final String cat;
  final bool open;
  final Color color;
  final double rating;
  final int reviews;
  final double dist;
  final String time;
  final int fee;
  final int min;
  final String? tag;
  final List<Item> items;
  const Store({
    required this.id,
    required this.name,
    required this.cat,
    required this.open,
    required this.color,
    required this.rating,
    required this.reviews,
    required this.dist,
    required this.time,
    required this.fee,
    required this.min,
    this.tag,
    required this.items,
  });
}

class Category {
  final String id;
  final String name;
  final IconData icon;
  final Color tint;
  const Category(this.id, this.name, this.icon, this.tint);
}

/// رقم خدمة العملاء على واتساب — مكان واحد بس، يتغير هنا.
const String supportWhatsapp = '';

const brand = Color(0xFF2F7D5D);
const brandDark = Color(0xFF235F45);
const brandSoft = Color(0xFFEAF4EF);
const pageBg = Color(0xFFF4F7F5);
const ink = Color(0xFF14201A);
const ink2 = Color(0xFF33453C);
const muted = Color(0xFF6C7A72);
const line = Color(0xFFE4EAE5);

const categories = <Category>[
  Category('restaurants', 'مطاعم', Icons.restaurant, Color(0xFFEAF4EF)),
  Category('market', 'سوبر ماركت', Icons.shopping_cart_outlined, Color(0xFFE8F1FB)),
  Category('pharmacy', 'صيدليات', Icons.local_pharmacy_outlined, Color(0xFFEAF7EE)),
  Category('shops', 'محلات', Icons.storefront_outlined, Color(0xFFFDF1E4)),
];

const offers = <Map<String, String>>[
  {'store': 'koshary-tarek', 'title': 'خصم 20% على أول طلب', 'sub': 'من كشري أبو طارق — لحد 30 جنيه'},
  {'store': 'amana-market', 'title': 'توصيل مجاني', 'sub': 'لطلبات الأمانة فوق 250 جنيه'},
];

List<Store> stores = <Store>[
  Store(
    id: 'koshary-tarek', name: 'كشري أبو طارق', cat: 'restaurants', open: true,
    color: Color(0xFF3E9A72), rating: 4.6, reviews: 312, dist: 0.4,
    time: '20–30 دقيقة', fee: 10, min: 30, tag: 'الأشهر',
    items: [
      Item('k1', 'كشري وسط', 'عدس ورز ومكرونة وصلصة وتقلية', 45, 'طبق'),
      Item('k2', 'كشري كبير', 'نفس المكونات بحجم أكبر', 60, 'طبق'),
      Item('k3', 'طاجن مكرونة بشاميل', 'مكرونة بالبشاميل في طاجن', 70, 'طاجن'),
      Item('k4', 'طاجن بطاطس بالفراخ', 'بطاطس وفراخ في الفرن', 85, 'طاجن'),
      Item('k5', 'رز بلبن', 'حلو بالحليب والمكسرات', 30, 'طبق'),
    ],
  ),
  Store(
    id: 'sharkawy', name: 'مشويات الشرقاوي', cat: 'restaurants', open: true,
    color: Color(0xFF2F7D5D), rating: 4.4, reviews: 188, dist: 1.1,
    time: '30–45 دقيقة', fee: 15, min: 100,
    items: [
      Item('s1', 'كباب بلدي', 'مشوي على الفحم', 850, 'كيلو'),
      Item('s2', 'كفتة بلدي', 'مشوية مع الطماطم', 720, 'كيلو'),
      Item('s3', 'فراخ مشوية', 'نص فرخة مع التتبيلة', 180, 'نص'),
      Item('s5', 'طحينة', 'طبق صغير', 20, 'طبق'),
    ],
  ),
  Store(
    id: 'nile-pizza', name: 'بيتزا النيل', cat: 'restaurants', open: true,
    color: Color(0xFF3C8F68), rating: 4.2, reviews: 96, dist: 1.6,
    time: '25–40 دقيقة', fee: 10, min: 50, tag: 'جديد',
    items: [
      Item('p1', 'بيتزا مارجريتا', 'جبنة موتزاريلا وصلصة طماطم', 130, 'وسط'),
      Item('p2', 'بيتزا فراخ', 'فراخ ورانش وجبنة', 175, 'وسط'),
      Item('p3', 'بيتزا مشكل', 'سجق وفراخ وخضار', 220, 'كبير'),
      Item('p4', 'باستا ألفريدو', 'كريمة وفراخ ومشروم', 150, 'طبق'),
    ],
  ),
  Store(
    id: 'elbatal-ful', name: 'فول وفلافل البطل', cat: 'restaurants', open: true,
    color: Color(0xFF4F9C77), rating: 4.7, reviews: 421, dist: 0.3,
    time: '15–25 دقيقة', fee: 8, min: 20,
    items: [
      Item('f1', 'ساندويتش فول', 'فول مدمس بالزيت والليمون', 15, 'ساندويتش'),
      Item('f2', 'ساندويتش طعمية', '٤ أقراص طازة', 12, 'ساندويتش'),
      Item('f3', 'بليلة', 'باللبن والسكر', 20, 'طبق'),
      Item('f4', 'شكشوكة', 'بيض وطماطم وفلفل', 25, 'طبق'),
    ],
  ),
  Store(
    id: 'amana-market', name: 'سوبر ماركت الأمانة', cat: 'market', open: true,
    color: Color(0xFF2C7BE5), rating: 4.3, reviews: 254, dist: 0.7,
    time: '30–45 دقيقة', fee: 12, min: 100, tag: 'توصيل مجاني',
    items: [
      Item('m1', 'زيت عباد الشمس', '١ لتر', 95, 'زجاجة'),
      Item('m2', 'أرز مصري', '١ كيلو', 45, 'كيس'),
      Item('m3', 'سكر', '١ كيلو', 42, 'كيس'),
      Item('m4', 'مكرونة', '٤٠٠ جرام', 25, 'كيس'),
      Item('m5', 'لبن', '١ لتر كامل الدسم', 48, 'علبة'),
      Item('m6', 'بيض', '٣٠ بيضة', 190, 'طبق'),
    ],
  ),
  Store(
    id: 'khodar-sayed', name: 'خضار وفاكهة الحاج سيد', cat: 'market', open: true,
    color: Color(0xFF3E9B4F), rating: 4.5, reviews: 143, dist: 0.9,
    time: '25–40 دقيقة', fee: 10, min: 40,
    items: [
      Item('v1', 'طماطم', 'طازة يومية', 25, 'كيلو'),
      Item('v2', 'بطاطس', 'مصرية', 20, 'كيلو'),
      Item('v3', 'خيار', 'طازة', 22, 'كيلو'),
      Item('v4', 'فراخ كاملة', 'طازة من الفجر', 165, 'كيلو'),
      Item('v5', 'لحمة بلدي', 'بتلو طازة', 450, 'كيلو'),
    ],
  ),
  Store(
    id: 'pharmacy-salem', name: 'صيدلية سيدي سالم', cat: 'pharmacy', open: true,
    color: Color(0xFF1E9E63), rating: 4.5, reviews: 207, dist: 0.5,
    time: '20–35 دقيقة', fee: 15, min: 50, tag: '٢٤ ساعة',
    items: [
      Item('ph1', 'بنادول إكسترا', '١٠ أقراص', 40, 'شريط'),
      Item('ph2', 'بروفين ٤٠٠', '٢٠ قرص', 55, 'علبة'),
      Item('ph3', 'فيتامين سي', '٣٠ قرص فوار', 65, 'علبة'),
      Item('ph4', 'محلول معالجة الجفاف', '٥ أكياس', 20, 'علبة'),
      Item('ph5', 'كمامات طبية', '٥٠ كمامة', 45, 'علبة'),
    ],
  ),
  Store(
    id: 'pharmacy-nour', name: 'صيدلية النور', cat: 'pharmacy', open: false,
    color: Color(0xFF178C82), rating: 4.1, reviews: 88, dist: 1.4,
    time: '25–40 دقيقة', fee: 15, min: 40,
    items: [
      Item('n1', 'حفاضات بيبي جوي', 'مقاس ٣ — ٣٠ حبة', 320, 'باكت'),
      Item('n2', 'حليب أطفال', '٤٠٠ جرام', 185, 'علبة'),
      Item('n3', 'كريم مرطب', '٢٠٠ مل', 120, 'أنبوب'),
      Item('n4', 'ترمومتر رقمي', 'قياس سريع', 220, 'جهاز'),
    ],
  ),
  Store(
    id: 'asil-sweets', name: 'حلواني الأصيل', cat: 'shops', open: true,
    color: Color(0xFFC98A12), rating: 4.6, reviews: 176, dist: 1.2,
    time: '30–50 دقيقة', fee: 15, min: 100,
    items: [
      Item('h1', 'بسبوسة', 'بالقشطة والمكسرات', 140, 'كيلو'),
      Item('h2', 'كنافة نابلسية', 'جبنة مشللة وشيرة', 180, 'كيلو'),
      Item('h3', 'بقلاوة', 'فستق حلبي', 260, 'كيلو'),
      Item('h4', 'جاتوه شيكولاتة', 'طبقات كاكاو وكريمة', 320, 'كيلو'),
    ],
  ),
  Store(
    id: 'amal-stationery', name: 'مكتبة الأمل', cat: 'shops', open: true,
    color: Color(0xFF3B6EA5), rating: 4.2, reviews: 57, dist: 0.8,
    time: '25–40 دقيقة', fee: 10, min: 30,
    items: [
      Item('st1', 'كشكول ٦٠ ورقة', 'مسطر', 25, 'كشكول'),
      Item('st2', 'أقلام جاف', 'علبة ١٠ أقلام', 60, 'علبة'),
      Item('st3', 'ورق طباعة A4', '٥٠٠ ورقة', 210, 'رزمة'),
      Item('st4', 'حبر طابعة', 'أسود', 180, 'خرطوشة'),
    ],
  ),
  Store(
    id: 'ward-shop', name: 'محل الورد والهدايا', cat: 'shops', open: true,
    color: Color(0xFFB4436C), rating: 4.8, reviews: 39, dist: 1.7,
    time: '35–50 دقيقة', fee: 20, min: 80, tag: 'جديد',
    items: [
      Item('w1', 'بوكيه ورد طبيعي', '١٥ وردة مع تغليف', 350, 'بوكيه'),
      Item('w2', 'علبة شوكولاتة', '٣٠٠ جرام', 220, 'علبة'),
      Item('w3', 'بالونات', '١٠ بالونات مع شريط', 90, 'طقم'),
    ],
  ),
];

void setStores(List<Store> next) {
  stores = List<Store>.from(next);
}

Store storeById(String id) => stores.firstWhere((s) => s.id == id);
Item? itemById(Store s, String id) {
  for (final it in s.items) {
    if (it.id == id) return it;
  }
  return null;
}

Category catById(String id) => categories.firstWhere((c) => c.id == id);

String money(num n) => '${n.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},')} ج.م';
