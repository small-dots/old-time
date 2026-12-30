import Foundation

extension Visit {
    static var examples: [Visit] {
        func entry(_ name: String, _ iso: String, _ lat: Double, _ lon: Double,
                   _ place: String, _ title: String, _ note: String) -> Visit {
            Visit(id: name, date: ISO8601DateFormatter().date(from: iso + "T09:00:00Z"),
                  point: Point(lat: lat, lon: lon), photos: [.example(name)], place: place,
                  title: title, note: note, favorite: name == "west",
                  region: RegionName(country: "中国", province: "浙江省", city: "杭州市"))
        }
        return [
            entry("tower", "2025-11-16", 30.231, 120.149, "雷峰塔", "搬家前的散步",
                  "明天就要搬走了。绕湖多走了半圈，把熟悉的风景又看了一遍。"),
            entry("lotus", "2024-07-06", 30.253, 120.13, "曲院风荷", "清晨六点的荷花",
                  "爸爸又背上了那台老相机。拍了一早上，最喜欢的却是我拍的他。"),
            entry("west", "2023-10-21", 30.241, 120.155, "柳浪闻莺", "陪妈妈等日落",
                  "妈妈说再坐五分钟。后来我们一直坐到最后一艘船靠岸。"),
            entry("coffee", "2022-04-17", 30.257, 120.165, "湖滨", "靠窗的老位子",
                  "那天下午谁也没看手机。一杯手冲凉透了，还是有说不完的话。"),
            entry("road", "2021-12-04", 30.255, 120.14, "孤山路", "放学的那条路",
                  "毕业以后再走这条路，才发现从校门到湖边，原来只有一首歌那么长。")
        ]
    }
}
