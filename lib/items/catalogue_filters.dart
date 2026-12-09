typedef CatalogueFilter = ({String label, Map<String, String> options});

const catalogueFilters = <String, CatalogueFilter>{
  'category': (
    label: 'Category',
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
    label: 'Condition',
    options: {'like_new': 'Sangat Baik', 'good': 'Baik', 'fair': 'Layak Pakai'},
  ),
  'listing_type': (
    label: 'Tipe Listing',
    options: {'sale': 'For sale', 'free': 'Free', 'swap': 'Swap'},
  ),
};

const catalogueSearchFilters = <String, CatalogueFilter>{
  'category': (
    label: 'Category',
    options: {
      'fashion': 'Fashion',
      'electronics': 'Electronics',
      'books': 'Books & Study',
      'home': 'Dorm Essentials',
      'skincare': 'Skincare',
      'kitchen_houseware': 'Kitchen & Houseware',
      'accessories': 'Accessories',
    },
  ),
  'condition': (
    label: 'Condition',
    options: {'like_new': 'Very good', 'good': 'Good', 'fair': 'Well used'},
  ),
  'listing_type': (
    label: 'Listing Type',
    options: {'sale': 'Sell', 'free': 'Free', 'swap': 'Exchange'},
  ),
};
