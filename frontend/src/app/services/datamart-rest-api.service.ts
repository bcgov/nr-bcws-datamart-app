import { inject, Injectable } from '@angular/core';
import { ApplicationStateService } from './application-state.service';
import { ApiDescriptions, DailyWeather, HourlyWeather, WeatherStation } from '../api-types';

export type FireCentre = {
    FIRE_CENTRE_CODE: string        // "0",
    FIRE_CENTRE_CODE_VW: string     // "0",
    DESCRIPTION: string             // "Out Of Province",
    DISPLAY_ORDER: number           // 5,
    EFFECTIVE_DATE: string          // "1999-01-01 00:00:00.000000",
    EXPIRY_DATE: string             // "9999-12-31 00:00:00.000000",
}

export type FireZone = {
    FIRE_ZONE_CODE: string          // "10",
    FIRE_ZONE_CODE_VW: string       // "10",
    DESCRIPTION: string             // "Robson Valley Zone",
    FIRE_CENTRE_CODE: string        // "8",
    FIRE_CENTRE_CODE_VW: string     // "8",
    DISPLAY_ORDER: number           // 33,
    EFFECTIVE_DATE: string          // "1999-01-01 00:00:00.000000",
    EXPIRY_DATE: string             // "9999-12-31 00:00:00.000000",
}

export type RestOptions = {
    filter?: string,
    orderby?: string,
    select?: string[]
    first?: number
}

function formatRestOptions( opt: RestOptions ): string {
    let out = []
    if ( opt.filter ) out.push( `$filter=${ opt.filter }` )
    if ( opt.orderby ) out.push( `$orderby=${ opt.orderby }` )
    if ( opt.select ) out.push( `$select=${ opt.select.join( ',' ) }` )
    if ( opt.first ) out.push( `$first=${ opt.first }` )
    return out.join( '&' )
}
 
@Injectable({
    providedIn: 'root',
})
export class DatamartRestApiService {
    applicationStateService = inject( ApplicationStateService )

    getHourlyWeather( opt: RestOptions ): Promise<HourlyWeather[]> {
        let url = `${ this.applicationStateService.environment.REST_BASE_URL }/hourly_weather?${ formatRestOptions( opt ) }`

        return fetchAllPages<HourlyWeather>( url, [], 10, 'getHourlyWeather' )
    }

    getDailyWeather( opt: RestOptions ): Promise<DailyWeather[]> {
        let url = `${ this.applicationStateService.environment.REST_BASE_URL }/daily_weather?${ formatRestOptions( opt ) }`

        return fetchAllPages<DailyWeather>( url, [], 10, 'getDailyWeather' )
    }

    getWeatherStations( opt: RestOptions ): Promise<WeatherStation[]> {
        let url = `${ this.applicationStateService.environment.REST_BASE_URL }/weather_stations?${ formatRestOptions( opt ) }`

        return fetchAllPages<WeatherStation>( url, [], 20, 'getActiveWeatherStations' )
    }

    getFireCentres() {
        let url = `${ this.applicationStateService.environment.REST_BASE_URL }/fire_centres`

        return fetchAllPages<FireCentre>( url, [], 20, 'getFireCentres' )
    }

    getFireZones() {
        let url = `${ this.applicationStateService.environment.REST_BASE_URL }/fire_zones`

        return fetchAllPages<FireZone>( url, [], 20, 'getFireZones' )
    }

    getOrgUnits() {
        let url = `${ this.applicationStateService.environment.REST_BASE_URL }/org_units`

        return fetchAllPages<FireZone>( url, [], 20, 'getOrgUnits' )
    }

    // attribute descriptions for each entity, taken from the schemas in the OpenAPI document
    getApiDescriptions(): Promise<ApiDescriptions> {
        let url = `${ this.applicationStateService.environment.REST_BASE_URL }/openapi`

        return fetchWithRetry( url, 'getApiDescriptions', 1 )
            .then( res => res.json() )
            .then( spec => {
                let schemas: { [ entity: string ]: { properties?: { [ attribute: string ]: { description?: string } } } } = spec?.components?.schemas ?? {}
                let out: ApiDescriptions = {}

                Object.entries( schemas ).forEach( ( [ entity, schema ] ) => {
                    out[ entity ] = {}

                    Object.entries( schema.properties ?? {} ).forEach( ( [ attribute, prop ] ) => {
                        let description = prop.description?.trim()
                        if ( description ) out[ entity ][ attribute ] = description
                    } )
                } )

                return out
            } )
    }
}

export function fetchAllPages<RESULT>( url: string, accum: RESULT[], maxPages: number, description: string ): Promise<RESULT[]> { 
    if ( maxPages == 0 ) return Promise.resolve( accum )

    return fetchWithRetry( url, description, 3 ) 
        .then( res => res.json() )
        .then( payload => {
            if ( payload.nextLink )
                return fetchAllPages( payload.nextLink, accum.concat( payload.value ), maxPages - 1, description )
            
            return accum.concat( payload.value )
        } )
}

// statuses where a quick retry has a reasonable chance of succeeding. Not 504: the gateway has
// already waited its full timeout, so retrying just multiplies how long the user waits for the failure.
const RETRYABLE_STATUS = [ 429, 502, 503 ]

class HttpStatusError extends Error {
    constructor( public status: number, statusText: string ) {
        super( `${ status } ${ statusText }` )
    }
}

export function fetchWithRetry( url: string, description: string, retries: number, delay = 1000 ): Promise<Response> {
    return fetch( url )
        .then( res => {
            if ( !res.ok ) {
                throw new HttpStatusError( res.status, res.statusText )
            }

            return res
        } )
        .catch( err => {
            // network errors (fetch rejects with TypeError) and retryable statuses are retried
            let retryable = !( err instanceof HttpStatusError ) || RETRYABLE_STATUS.includes( err.status )

            if ( retryable && retries > 0 ) {
                console.warn( `${ description } failed: ${ err }, retrying` )

                return new Promise( res => { setTimeout( res, delay ) } )
                    .then( () => {
                        return fetchWithRetry( url, description, retries - 1 )
                    } )
            }
            else {
                console.error( `${ description } failed: ${ err }` )

                throw Error( `${ description } failed` )
            }
        } )
}

