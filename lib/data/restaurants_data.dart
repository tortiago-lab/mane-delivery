import '../models/restaurant.dart';

final List<Restaurant> restaurants = [
  Restaurant(
    name: "Burger King",
    image: "https://images.unsplash.com/photo-1568901346375-23c9450c58cd",
    category: "Hambúrguer",
    deliveryTime: "25-35 min",
    rating: 4.7,
    deliveryFee: 5.99,
  ),

  Restaurant(
    name: "McDonald's",
    image: "https://images.unsplash.com/photo-1612392062631-94dd858cba88",
    category: "Fast Food",
    deliveryTime: "20-30 min",
    rating: 4.8,
    deliveryFee: 4.99,
  ),

  Restaurant(
    name: "Subway",
    image: "https://images.unsplash.com/photo-1509722747041-616f39b57569",
    category: "Lanches",
    deliveryTime: "15-25 min",
    rating: 4.6,
    deliveryFee: 3.99,
  ),

  Restaurant(
    name: "Pizzaria Floripa",
    image: "https://images.unsplash.com/photo-1513104890138-7c749659a591",
    category: "Pizza",
    deliveryTime: "35-45 min",
    rating: 4.9,
    deliveryFee: 6.99,
  ),
];
