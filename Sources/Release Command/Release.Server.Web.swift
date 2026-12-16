#if Command
    import Byte
    import Cardinal
    import HTTP
    import HTTP_Client
    import HTTP_Client_Network
    import IETF_RFC_3986
    import IETF_RFC_791
    import IETF_RFC_9110
    import IP_Address

    extension Release.Server.Web {
        static var network: Self {
            Self(ask: { input in
                let question = input.question
                let address: IETF.RFC.`3986`.URI
                do throws(IETF.RFC.`3986`.Error) {
                    address = try IETF.RFC.`3986`.URI(question.address)
                } catch {
                    return .init(status: nil, failure: "\(question.address) is no address: \(error)")
                }
                var fields: [IETF.RFC.`9110`.Field] = []
                for (name, value) in question.headers.sorted(by: { $0.key < $1.key }) {
                    do throws(IETF.RFC.`9110`.Field.Error) {
                        fields.append(try IETF.RFC.`9110`.Field(name: name, value: value))
                    } catch {
                        return .init(status: nil, failure: "the header \(name) is not one: \(error)")
                    }
                }
                let request = IETF.RFC.`9110`.Message.Request<[Byte]>(
                    method: IETF.RFC.`9110`.Method(rawValue: question.method),
                    target: .resource(address),
                    headers: IETF.RFC.`9110`.Message.Headers(fields),
                    content: question.body.map { Swift.Array($0.utf8).map(Byte.init(bitPattern:)) }
                )
                let limit = Cardinal(UInt(16 << 20))
                let client =
                    question.local
                    ? HTTP.Client.network(at: .v4(IETF.RFC.`791`.IPv4.Address(rawValue: 0x7F00_0001)), limit: limit, timeout: question.timeout)
                    : HTTP.Client.network(limit: limit, timeout: question.timeout)
                do throws(HTTP.Client.Error) {
                    let response = try await client.send(request)
                    return .init(status: response.status, body: Swift.String(decoding: (response.content ?? []).map(\.bitPattern), as: UTF8.self))
                } catch {
                    return .init(status: nil, failure: "\(error)")
                }
            })
        }
    }
#endif
