import Foundation
@main struct HelloEventTests {
    static func main() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let past = HelloCalendarEvent(title:"Pasado",start:now.addingTimeInterval(-1),allDay:false)
        let first = HelloCalendarEvent(title:"Reunión",start:now.addingTimeInterval(60),allDay:false)
        let second = HelloCalendarEvent(title:"Otro",start:now.addingTimeInterval(120),allDay:false)
        assert(HelloEventPolicy.next([past],at:now) == .empty)
        assert(HelloEventPolicy.next([second,past,first],at:now) == .event(first))
        assert(HelloEventPolicy.next([first,second],at:first.start.addingTimeInterval(1)) == .event(second))
        assert(HelloEventReading.empty.asset == "SmallInfoEventPlus")
        assert(HelloEventReading.event(first).asset == "SmallInfoEventOne")
        assert(HelloEventReading.permission.asset == nil)
        assert(HelloEventReading.unavailable.asset == nil)
        assert(HelloEventReading.event(first).text(at:now).hasSuffix("\nReunión"))
        assert(HelloEventPolicy.refresh(at:now,event:.event(first),weather:now.addingTimeInterval(1800)) == first.start)
        assert(HelloEventPolicy.refresh(at:now,event:.empty,weather:now.addingTimeInterval(120)) == now.addingTimeInterval(120))
        assert(HelloEventPolicy.kinds.count == 5)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: -10800)!
        let day = cal.startOfDay(for: now)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: day)!
        let later = cal.date(byAdding: .day, value: 2, to: day)!
        let holiday = HelloCalendarEvent(title:"Feriado", start:day, allDay:true, end:tomorrow)
        let future = HelloCalendarEvent(title:"Pasado mañana",start:later,allDay:true)
        let nextDay = HelloCalendarEvent(title:"Mañana",start:tomorrow,allDay:true,end:later)
        assert(HelloEventPolicy.next([holiday,future],at:now,calendar:cal) == .event(holiday))
        assert(HelloEventPolicy.next([future],at:now,calendar:cal) == .empty)
        assert(HelloEventPolicy.next([nextDay],at:now,calendar:cal) == .event(nextDay))
        assert(HelloEventPolicy.next([holiday],at:tomorrow,calendar:cal) == .empty)
        assert(holiday.allDay && HelloEventReading.event(holiday).text(at:now,calendar:cal).contains("Todo el día"))
        assert(HelloEventReading.empty.text(at:now,calendar:cal) == "No hay eventos para\nel día de hoy")
        let ongoing = HelloCalendarEvent(title:"En curso",start:now.addingTimeInterval(-60),allDay:false,end:now.addingTimeInterval(60))
        assert(HelloEventPolicy.next([ongoing],at:now,calendar:cal) == .event(ongoing))
        print("18 Hello event assertions passed, including holidays and today/tomorrow boundary")
    }
}
