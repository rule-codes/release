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
                let limit = Cardinal(UInt(16 << 20))
                let client =
                    switch question.route {
                    case .loopback: HTTP.Client.network(at: .v4(IETF.RFC.`791`.IPv4.Address(rawValue: 0x7F00_0001)), limit: limit, timeout: question.timeout)
                    case .network: HTTP.Client.network(limit: limit, timeout: question.timeout)
                    }
                do throws(HTTP.Client.Error) {
                    let response = try await client.send(request(question))
                    return answer(response)
                } catch {
                    return .init(status: nil, failure: "\(error)")
                }
            })
        }

        static func request(_ question: Release.Server.Question) -> IETF.RFC.`9110`.Message.Request<[Byte]> {
            IETF.RFC.`9110`.Message.Request<[Byte]>(
                method: question.method,
                target: .resource(question.address),
                headers: IETF.RFC.`9110`.Message.Headers(question.headers),
                content: question.body.map { Swift.Array($0.utf8).map(Byte.init(bitPattern:)) }
            )
        }

        static func answer(_ response: IETF.RFC.`9110`.Message.Response<[Byte]>) -> Release.Server.Answer {
            Release.Server.Answer(
                status: response.status,
                headers: response.headers,
                body: Swift.String(decoding: (response.content ?? []).map(\.bitPattern), as: UTF8.self)
            )
        }
    }
#endif
