import Command
import Delivery
import Delivery_Server_Check

if Command.arguments(appending: "DELIVERY_FLAGS").contains("--script") {
    print(Delivery.Server.Check.script)
} else {
    try await Delivery.Server.Check.serve()
}
