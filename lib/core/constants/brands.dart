import 'package:flutter/material.dart';
class BrandInfo {
  final String id, name, nameBn;
  final Color color;
  final String tagline;
  const BrandInfo({required this.id, required this.name, required this.nameBn, required this.color, required this.tagline});
}
const kBrands = <BrandInfo>[
  BrandInfo(id:'vivo', name:'Vivo', nameBn:'ভিভো', color:Color(0xFF415FFF), tagline:'Camera & Music'),
  BrandInfo(id:'oppo', name:'Oppo', nameBn:'অপো', color:Color(0xFF0A7A42), tagline:'Camera Phone'),
  BrandInfo(id:'honor', name:'Honor', nameBn:'অনার', color:Color(0xFF00A8E0), tagline:'For the Brave'),
  BrandInfo(id:'tecno', name:'Tecno', nameBn:'টেকনো', color:Color(0xFF1B4F9C), tagline:'Stop At Nothing'),
  BrandInfo(id:'itel', name:'Itel', nameBn:'আইটেল', color:Color(0xFFE60012), tagline:'Enjoy Better Life'),
  BrandInfo(id:'infinix', name:'Infinix', nameBn:'ইনফিনিক্স', color:Color(0xFF6CBE45), tagline:'The Future Is Now'),
  BrandInfo(id:'samsung', name:'Samsung', nameBn:'স্যামসাং', color:Color(0xFF1428A0), tagline:'Galaxy'),
  BrandInfo(id:'xiaomi', name:'Xiaomi / Mi', nameBn:'শাওমি / মি', color:Color(0xFFFF6900), tagline:'Just For Fans'),
];
