typedef CatalogueFilter = ({String label, Map<String, String> options});

const catalogueFilters = <String, CatalogueFilter>{
  'category': (
    label: 'Kategori',
    options: {
      'fashion': 'Fashion',
      'electronics': 'Elektronik',
      'books': 'Buku & Keperluan Kuliah',
      'home': 'Perlengkapan Kos',
      'skincare': 'Skincare',
      'kitchen_houseware': 'Alat Masak & Houseware',
      'accessories': 'Aksesoris',
    },
  ),
  'condition': (
    label: 'Kondisi',
    options: {'like_new': 'Sangat Baik', 'good': 'Baik', 'fair': 'Layak Pakai'},
  ),
  'listing_type': (
    label: 'Tipe Listing',
    options: {'sale': 'Jual', 'free': 'Gratis', 'swap': 'Tukar'},
  ),
};
